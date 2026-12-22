// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {
    IAccessControlDefaultAdminRules
} from "@openzeppelin/contracts/access/extensions/IAccessControlDefaultAdminRules.sol";
import {VirtueAuditRegistry} from "../VirtueAuditRegistry.sol";
import {vm} from "./Vm.sol";

contract VirtueAuditRegistryTest {
    address constant ADMIN = address(0xA11CE);
    address constant RECORDER = address(0x4EC);
    address constant TRADER = address(0x7);
    VirtueAuditRegistry registry;

    event VirtueRecorded(
        bytes32 indexed tradeId,
        address indexed trader,
        uint256 gi,
        uint256 yu,
        uint256 jin,
        uint256 meiyo,
        uint256 jisei
    );

    function setUp() public {
        registry = new VirtueAuditRegistry(ADMIN, RECORDER);
    }

    function testFuzz_ScoresAddUp(uint256[5] memory a, uint256[5] memory b) public {
        uint256 sum;
        for (uint256 i; i < 5; i++) {
            a[i] %= 1001;
            b[i] %= 1001;
            sum += a[i] + b[i];
        }
        vm.expectEmit(address(registry));
        emit VirtueRecorded("1", TRADER, a[0], a[1], a[2], a[3], a[4]);
        _record("1", a);
        _record("2", b);
        (uint256 gi, uint256 yu, uint256 jin, uint256 meiyo, uint256 jisei) = registry.userVirtues(TRADER);
        assert(gi == a[0] + b[0] && yu == a[1] + b[1] && jin == a[2] + b[2]);
        assert(meiyo == a[3] + b[3] && jisei == a[4] + b[4]);
        assert(registry.getTotalTradeVirtue(TRADER) == sum);
    }

    function testFuzz_OnlyRecorderCanRecord(address caller) public {
        vm.assume(caller != RECORDER);
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, caller, registry.RECORDER_ROLE()
            )
        );
        vm.prank(caller);
        registry.recordTradeScore("1", TRADER, 1, 1, 1, 1, 1);
    }

    function testFuzz_EachVirtueIsCapped(uint256 points, uint256 which) public {
        vm.assume(points > 1000);
        uint256[5] memory v;
        v[which % 5] = points;
        vm.expectRevert(VirtueAuditRegistry.TooManyPoints.selector);
        _record("1", v);
    }

    function testFuzz_TradeCountsOnce(bytes32 id) public {
        uint256[5] memory v = [uint256(1), 2, 3, 4, 5];
        _record(id, v);
        vm.expectRevert(abi.encodeWithSelector(VirtueAuditRegistry.TradeAlreadyRecorded.selector, id));
        _record(id, v);
        assert(registry.getTotalTradeVirtue(TRADER) == 15);
    }

    function test_ZeroTraderRejected() public {
        vm.expectRevert(VirtueAuditRegistry.ZeroTrader.selector);
        vm.prank(RECORDER);
        registry.recordTradeScore("1", address(0), 1, 1, 1, 1, 1);
    }

    function test_ZeroAdminRejectedAndRecorderOptional() public {
        assert(!new VirtueAuditRegistry(ADMIN, address(0)).hasRole(registry.RECORDER_ROLE(), address(0)));
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControlDefaultAdminRules.AccessControlInvalidDefaultAdmin.selector, address(0)
            )
        );
        new VirtueAuditRegistry(address(0), RECORDER);
    }

    function test_AdminCanRevokeRecorder() public {
        bytes32 role = registry.RECORDER_ROLE();
        vm.prank(ADMIN);
        registry.revokeRole(role, RECORDER);
        assert(!registry.hasRole(role, RECORDER));
    }

    function test_AdminTransferTakesTwoStepsAndADay() public {
        address next = address(0xB0B);
        vm.prank(ADMIN);
        registry.beginDefaultAdminTransfer(next);
        (, uint48 ready) = registry.pendingDefaultAdmin();
        assert(ready == block.timestamp + 1 days);
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControlDefaultAdminRules.AccessControlEnforcedDefaultAdminDelay.selector, ready
            )
        );
        vm.prank(next);
        registry.acceptDefaultAdminTransfer();
        vm.warp(uint256(ready) + 1);
        vm.prank(next);
        registry.acceptDefaultAdminTransfer();
        assert(registry.owner() == next);
    }

    function _record(bytes32 id, uint256[5] memory v) private {
        vm.prank(RECORDER);
        registry.recordTradeScore(id, TRADER, v[0], v[1], v[2], v[3], v[4]);
    }
}
