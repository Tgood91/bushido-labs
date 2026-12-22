// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {BushidoBased_Zora_v2} from "../contracts/BushidoBased_Zora_v2.sol";
import {DeployBushidoLabs} from "../script/DeployBushidoLabs.s.sol";
import {vm} from "./Vm.sol";

contract BushidoBasedZoraV2Test {
    address constant OWNER = address(0xA11CE);
    BushidoBased_Zora_v2 log;

    event ExecutionLogged(string strategy, uint256 amount, uint256 timestamp);

    function setUp() public {
        log = new BushidoBased_Zora_v2(OWNER);
    }

    function testFuzz_OwnerLogs(string calldata strategy, uint256 amount) public {
        vm.assume(bytes(strategy).length != 0);
        vm.expectEmit(address(log));
        emit ExecutionLogged(strategy, amount, block.timestamp);
        vm.prank(OWNER);
        log.logStrategyExecution(strategy, amount);
    }

    function testFuzz_OthersCannotLog(address caller) public {
        vm.assume(caller != OWNER);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, caller));
        vm.prank(caller);
        log.logStrategyExecution("x", 1);
    }

    function test_EmptyNameAndRenounceRejected() public {
        vm.expectRevert(BushidoBased_Zora_v2.EmptyStrategy.selector);
        vm.prank(OWNER);
        log.logStrategyExecution("", 1);
        vm.expectRevert(BushidoBased_Zora_v2.RenounceDisabled.selector);
        vm.prank(OWNER);
        log.renounceOwnership();
    }

    function testFuzz_DeployScriptRefusesOtherChains(uint64 id) public {
        vm.assume(id != 84532 && id != 0);
        DeployBushidoLabs script = new DeployBushidoLabs();
        vm.chainId(id);
        vm.expectRevert(DeployBushidoLabs.BaseSepoliaOnly.selector);
        script.run();
    }
}
