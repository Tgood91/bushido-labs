// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {
    AccessControlDefaultAdminRules
} from "@openzeppelin/contracts/access/extensions/AccessControlDefaultAdminRules.sol";

/// @title VirtueAuditRegistry
/// @notice Running total of each trader's five trading virtues, written by an approved recorder.
/// @dev    Each trade counts once, so a recorder can safely retry. Points are capped per trade, so no
///         recorder can overflow a total and lock a trader's score. Changing the admin takes two steps
///         and a one-day wait.
contract VirtueAuditRegistry is AccessControlDefaultAdminRules {
    struct VirtueScore {
        uint256 gi; // Righteousness
        uint256 yu; // Courage
        uint256 jin; // Benevolence
        uint256 meiyo; // Honour
        uint256 jisei; // Self-Control
    }

    bytes32 public constant RECORDER_ROLE = keccak256("RECORDER_ROLE");
    uint48 public constant ADMIN_TRANSFER_DELAY = 1 days;
    /// @notice Most points one trade can add to one virtue.
    uint256 public constant MAX_POINTS_PER_VIRTUE = 1_000;

    mapping(address trader => VirtueScore) public userVirtues;
    mapping(bytes32 tradeId => bool) public tradeRecorded;

    event VirtueRecorded(
        bytes32 indexed tradeId,
        address indexed trader,
        uint256 gi,
        uint256 yu,
        uint256 jin,
        uint256 meiyo,
        uint256 jisei
    );

    error ZeroTrader();
    error TradeAlreadyRecorded(bytes32 tradeId);
    error TooManyPoints();

    /// @param admin grants and revokes recorders
    /// @param recorder first recorder, or zero to add one later
    constructor(address admin, address recorder) AccessControlDefaultAdminRules(ADMIN_TRANSFER_DELAY, admin) {
        if (recorder != address(0)) _grantRole(RECORDER_ROLE, recorder);
    }

    /// @param tradeId unique per trade, e.g. a hash of chain id, transaction hash and log index
    function recordTradeScore(
        bytes32 tradeId,
        address trader,
        uint256 gi,
        uint256 yu,
        uint256 jin,
        uint256 meiyo,
        uint256 jisei
    ) external onlyRole(RECORDER_ROLE) {
        if (trader == address(0)) revert ZeroTrader();
        if (tradeRecorded[tradeId]) revert TradeAlreadyRecorded(tradeId);
        if (
            gi > MAX_POINTS_PER_VIRTUE || yu > MAX_POINTS_PER_VIRTUE || jin > MAX_POINTS_PER_VIRTUE
                || meiyo > MAX_POINTS_PER_VIRTUE || jisei > MAX_POINTS_PER_VIRTUE
        ) revert TooManyPoints();

        tradeRecorded[tradeId] = true;
        VirtueScore storage score = userVirtues[trader];
        score.gi += gi;
        score.yu += yu;
        score.jin += jin;
        score.meiyo += meiyo;
        score.jisei += jisei;

        emit VirtueRecorded(tradeId, trader, gi, yu, jin, meiyo, jisei);
    }

    function getTotalTradeVirtue(address trader) external view returns (uint256) {
        VirtueScore memory s = userVirtues[trader];
        return s.gi + s.yu + s.jin + s.meiyo + s.jisei;
    }
}
