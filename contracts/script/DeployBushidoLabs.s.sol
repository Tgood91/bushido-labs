// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {VirtueAuditRegistry} from "../VirtueAuditRegistry.sol";
import {BushidoBased_Zora_v2} from "../contracts/BushidoBased_Zora_v2.sol";
import {ERC1155Faucet} from "../contracts/ERC1155Faucet.sol";
import {vm} from "../test/Vm.sol";

/// @notice Base Sepolia only. Mainnet needs an audit and explicit approval first.
/// DEPLOYER pays gas. Optional: OWNER (default DEPLOYER), RECORDER (default none), FAUCET_URI.
contract DeployBushidoLabs {
    error BaseSepoliaOnly();
    error SeparateRecorderRequired();

    function run()
        external
        returns (VirtueAuditRegistry registry, ERC1155Faucet faucet, BushidoBased_Zora_v2 executionLog)
    {
        if (block.chainid != 84532) revert BaseSepoliaOnly();
        address deployer = vm.envAddress("DEPLOYER");
        address owner = vm.envOr("OWNER", deployer);
        address recorder = vm.envOr("RECORDER", address(0));
        string memory uri = vm.envOr("FAUCET_URI", string(""));
        // The recorder key sits on a server; it must not also control the contracts.
        if (recorder != address(0) && (recorder == owner || recorder == deployer)) revert SeparateRecorderRequired();

        vm.startBroadcast(deployer);
        registry = new VirtueAuditRegistry(owner, recorder);
        faucet = new ERC1155Faucet(uri, owner);
        executionLog = new BushidoBased_Zora_v2(owner);
        vm.stopBroadcast();
    }
}
