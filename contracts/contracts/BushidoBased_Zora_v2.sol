// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable, Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";

/// @title BushidoBased_Zora_v2
/// @notice Public log of strategy executions. This is not a token: it has a name and symbol but no
///         supply, balances or transfers.
/// @dev    Entries are the owner's own statements. Nothing on chain checks them.
contract BushidoBased_Zora_v2 is Ownable2Step {
    string public constant name = "Bushido Virtuals Base Zora";
    string public constant symbol = "BUSHIDO";

    /// @dev `strategy` is not indexed: an indexed string is stored only as a hash and can't be read back.
    event ExecutionLogged(string strategy, uint256 amount, uint256 timestamp);

    error EmptyStrategy();
    error RenounceDisabled();

    constructor(address owner_) Ownable(owner_) {}

    function logStrategyExecution(string calldata strategy, uint256 amount) external onlyOwner {
        if (bytes(strategy).length == 0) revert EmptyStrategy();
        emit ExecutionLogged(strategy, amount, block.timestamp);
    }

    /// @dev Without an owner nobody could log again.
    function renounceOwnership() public pure override {
        revert RenounceDisabled();
    }
}
