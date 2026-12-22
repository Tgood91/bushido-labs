// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable, Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ERC1155} from "@openzeppelin/contracts/token/ERC1155/ERC1155.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

/// @title ERC1155Faucet
/// @notice Free tokens, one claim per address per day. The owner opens each token id with a limit per
///         claim and a total supply. Every id starts closed.
/// @dev    One person can claim from many addresses, so the cooldown only slows claims down.
///         `maxSupply` is the real limit. Do not give these tokens value.
contract ERC1155Faucet is ERC1155, Ownable2Step, Pausable {
    struct Drop {
        uint256 maxPerClaim; // zero = closed
        uint256 maxSupply;
        uint256 minted;
    }

    uint256 public constant CLAIM_COOLDOWN = 1 days;

    mapping(address account => uint256) public lastClaim;
    mapping(uint256 id => Drop) public drops;

    event DropSet(uint256 indexed id, uint256 maxPerClaim, uint256 maxSupply);

    error CooldownActive(uint256 availableAt);
    error DropClosed();
    error ZeroAmount();
    error ClaimTooLarge();
    error SupplyExceeded();
    error SupplyBelowMinted();
    error RenounceDisabled();

    constructor(string memory uri_, address owner_) ERC1155(uri_) Ownable(owner_) {}

    function claimTokens(uint256 id, uint256 amount) external whenNotPaused {
        Drop storage drop = drops[id];
        if (drop.maxPerClaim == 0) revert DropClosed();
        if (amount == 0) revert ZeroAmount();
        if (amount > drop.maxPerClaim) revert ClaimTooLarge();
        if (amount > drop.maxSupply - drop.minted) revert SupplyExceeded();
        uint256 availableAt = lastClaim[msg.sender] + CLAIM_COOLDOWN;
        if (block.timestamp < availableAt) revert CooldownActive(availableAt);

        // Written before the mint, which calls the receiver if it is a contract.
        lastClaim[msg.sender] = block.timestamp;
        drop.minted += amount;
        _mint(msg.sender, id, amount, "");
    }

    /// @notice Open, change or close (maxPerClaim = 0) a token id.
    function setDrop(uint256 id, uint256 maxPerClaim, uint256 maxSupply) external onlyOwner {
        Drop storage drop = drops[id];
        if (maxSupply < drop.minted) revert SupplyBelowMinted();
        drop.maxPerClaim = maxPerClaim;
        drop.maxSupply = maxSupply;
        emit DropSet(id, maxPerClaim, maxSupply);
    }

    function setURI(string calldata newUri) external onlyOwner {
        _setURI(newUri);
    }

    /// @notice Stops claims. Transfers keep working.
    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    /// @dev Without an owner nobody could pause or close a drop.
    function renounceOwnership() public pure override {
        revert RenounceDisabled();
    }
}
