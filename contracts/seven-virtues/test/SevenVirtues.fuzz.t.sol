// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {SevenVirtues} from "../src/SevenVirtues.sol";

/// Only the Foundry cheatcodes used here, so forge-std is not needed.
interface Vm {
    function assume(bool) external pure;
    function prank(address) external;
    function expectRevert(bytes calldata) external;
}

Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
uint256 constant SUPPLY = 7_777_111e18;

contract SevenVirtuesFuzzTest {
    address constant HOLDER = address(0xA11CE);
    SevenVirtues token;

    function setUp() public {
        token = new SevenVirtues(HOLDER);
    }

    function testFuzz_mintsAllToRecipient(address recipient) public {
        vm.assume(recipient != address(0));
        SevenVirtues t = new SevenVirtues(recipient);
        assert(t.totalSupply() == SUPPLY && t.balanceOf(recipient) == SUPPLY);
    }

    function testFuzz_transferMovesExactAmount(address to, uint256 amount) public {
        vm.assume(to != address(0) && to != HOLDER);
        amount %= SUPPLY + 1;
        vm.prank(HOLDER);
        assert(token.transfer(to, amount));
        assert(token.balanceOf(to) == amount);
        assert(token.balanceOf(HOLDER) == SUPPLY - amount);
        assert(token.totalSupply() == SUPPLY);
    }

    function testFuzz_cannotSpendMoreThanBalance(address to, uint256 balance, uint256 amount) public {
        vm.assume(to != address(0) && to != HOLDER);
        balance %= SUPPLY + 1;
        amount = balance + 1 + (amount % (type(uint256).max - balance));
        vm.prank(HOLDER);
        token.transfer(address(this), balance);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, address(this), balance, amount)
        );
        token.transfer(to, amount);
    }

    function testFuzz_transferFromSpendsAllowance(address to, uint256 allowed, uint256 amount) public {
        vm.assume(to != address(0) && to != HOLDER);
        amount %= SUPPLY + 1;
        if (allowed < amount) allowed = amount;
        vm.prank(HOLDER);
        token.approve(address(this), allowed);
        assert(token.transferFrom(HOLDER, to, amount));
        assert(token.balanceOf(to) == amount);
        // An allowance of the maximum value is treated as unlimited.
        uint256 left = allowed == type(uint256).max ? allowed : allowed - amount;
        assert(token.allowance(HOLDER, address(this)) == left);
    }

    function testFuzz_cannotExceedAllowance(address spender, address to, uint256 allowed, uint256 amount) public {
        vm.assume(spender != address(0) && to != address(0));
        amount = 1 + (amount % SUPPLY);
        allowed %= amount;
        vm.prank(HOLDER);
        token.approve(spender, allowed);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, allowed, amount)
        );
        vm.prank(spender);
        token.transferFrom(HOLDER, to, amount);
    }
}

/// Makes random valid transfers and approvals between four accounts.
contract Handler {
    SevenVirtues public immutable token = new SevenVirtues(actor(0));

    function actor(uint256 seed) public pure returns (address) {
        return address(uint160(0x1000 + (seed % 4)));
    }

    function transfer(uint256 from, uint256 to, uint256 amount) external {
        amount %= token.balanceOf(actor(from)) + 1;
        vm.prank(actor(from));
        token.transfer(actor(to), amount);
    }

    function approveAndTransferFrom(uint256 from, uint256 spender, uint256 to, uint256 amount) external {
        amount %= token.balanceOf(actor(from)) + 1;
        vm.prank(actor(from));
        token.approve(actor(spender), amount);
        vm.prank(actor(spender));
        token.transferFrom(actor(from), actor(to), amount);
    }
}

contract SevenVirtuesInvariantTest {
    Handler handler;

    function setUp() public {
        handler = new Handler();
    }

    function targetContracts() public view returns (address[] memory targets) {
        targets = new address[](1);
        targets[0] = address(handler);
    }

    function invariant_supplyIsFixedAndFullyAccountedFor() public view {
        SevenVirtues token = handler.token();
        uint256 sum;
        for (uint256 i; i < 4; ++i) sum += token.balanceOf(handler.actor(i));
        assert(sum == SUPPLY && token.totalSupply() == SUPPLY);
    }
}
