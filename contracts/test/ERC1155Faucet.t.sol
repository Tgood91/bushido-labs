// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ERC1155Faucet} from "../contracts/ERC1155Faucet.sol";
import {vm} from "./Vm.sol";

/// @dev Tries to claim again from inside the mint callback.
contract ReentrantClaimer {
    bool public blocked;

    function attack(ERC1155Faucet faucet) external {
        faucet.claimTokens(1, 1);
    }

    function onERC1155Received(address, address, uint256, uint256, bytes calldata) external returns (bytes4) {
        try ERC1155Faucet(msg.sender).claimTokens(1, 1) {}
        catch {
            blocked = true;
        }
        return this.onERC1155Received.selector;
    }
}

contract ERC1155FaucetTest {
    address constant OWNER = address(0xA11CE);
    address constant USER = address(0xB0B);
    ERC1155Faucet faucet;

    function setUp() public {
        vm.warp(1_800_000_000);
        faucet = new ERC1155Faucet("ipfs://x/{id}.json", OWNER);
        vm.prank(OWNER);
        faucet.setDrop(1, 10, 25);
    }

    function testFuzz_ClaimWithinLimits(uint256 amount) public {
        amount = 1 + amount % 10;
        _claim(USER, 1, amount);
        (,, uint256 minted) = faucet.drops(1);
        assert(faucet.balanceOf(USER, 1) == amount && minted == amount);
    }

    function testFuzz_ClaimOverLimitReverts(uint256 amount) public {
        vm.assume(amount > 10);
        vm.expectRevert(ERC1155Faucet.ClaimTooLarge.selector);
        _claim(USER, 1, amount);
    }

    function testFuzz_UnopenedIdsAreClosed(uint256 id, uint256 amount) public {
        vm.assume(id != 1);
        vm.expectRevert(ERC1155Faucet.DropClosed.selector);
        _claim(USER, id, amount);
    }

    function testFuzz_CooldownIsOneDayAcrossIds(uint256 wait) public {
        vm.prank(OWNER);
        faucet.setDrop(2, 10, 25);
        _claim(USER, 1, 1);
        uint256 ready = block.timestamp + 1 days;
        vm.warp(block.timestamp + wait % 1 days);
        vm.expectRevert(abi.encodeWithSelector(ERC1155Faucet.CooldownActive.selector, ready));
        _claim(USER, 2, 1);
        vm.warp(ready);
        _claim(USER, 2, 1);
    }

    function testFuzz_SupplyNeverExceeded(uint256[8] memory amounts) public {
        uint256 total;
        for (uint160 i; i < 8; i++) {
            uint256 amount = 1 + amounts[i] % 10;
            if (total + amount > 25) vm.expectRevert(ERC1155Faucet.SupplyExceeded.selector);
            else total += amount;
            _claim(address(0x1000 + i), 1, amount);
        }
        (,, uint256 minted) = faucet.drops(1);
        assert(minted == total && total <= 25);
    }

    function testFuzz_OnlyOwnerControls(address caller) public {
        vm.assume(caller != OWNER);
        bytes memory denied = abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, caller);
        vm.expectRevert(denied);
        vm.prank(caller);
        faucet.setDrop(1, 1, 100);
        vm.expectRevert(denied);
        vm.prank(caller);
        faucet.setURI("x");
        vm.expectRevert(denied);
        vm.prank(caller);
        faucet.pause();
        vm.expectRevert(denied);
        vm.prank(caller);
        faucet.unpause();
        vm.expectRevert(denied);
        vm.prank(caller);
        faucet.transferOwnership(caller);
    }

    function test_ReentryIsBlocked() public {
        ReentrantClaimer bad = new ReentrantClaimer();
        bad.attack(faucet);
        assert(bad.blocked() && faucet.balanceOf(address(bad), 1) == 1);
    }

    function test_ZeroAmountRejected() public {
        vm.expectRevert(ERC1155Faucet.ZeroAmount.selector);
        _claim(USER, 1, 0);
    }

    function test_SupplyCannotDropBelowMintedAndDropCanClose() public {
        _claim(USER, 1, 10);
        vm.expectRevert(ERC1155Faucet.SupplyBelowMinted.selector);
        vm.prank(OWNER);
        faucet.setDrop(1, 10, 9);
        vm.prank(OWNER);
        faucet.setDrop(1, 0, 10);
        vm.expectRevert(ERC1155Faucet.DropClosed.selector);
        _claim(address(0xCAFE), 1, 1);
    }

    function test_PauseStopsClaims() public {
        vm.prank(OWNER);
        faucet.pause();
        vm.expectRevert(Pausable.EnforcedPause.selector);
        _claim(USER, 1, 1);
        vm.prank(OWNER);
        faucet.unpause();
        _claim(USER, 1, 1);
    }

    function test_OwnerHandoverTakesTwoStepsAndCannotBeRenounced() public {
        vm.prank(OWNER);
        faucet.transferOwnership(USER);
        assert(faucet.owner() == OWNER);
        vm.prank(USER);
        faucet.acceptOwnership();
        assert(faucet.owner() == USER);
        vm.expectRevert(ERC1155Faucet.RenounceDisabled.selector);
        vm.prank(USER);
        faucet.renounceOwnership();
    }

    function test_OwnerCanChangeURI() public {
        vm.prank(OWNER);
        faucet.setURI("ipfs://y");
        assert(keccak256(bytes(faucet.uri(1))) == keccak256("ipfs://y"));
    }

    function _claim(address who, uint256 id, uint256 amount) private {
        vm.prank(who);
        faucet.claimTokens(id, amount);
    }
}
