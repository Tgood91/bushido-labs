// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @title Seven Virtues (SEVENV)
/// @notice Fixed-supply ERC-20. The whole supply is minted once, at deployment.
/// There is no owner, mint, pause, blocklist, transfer fee or upgrade path.
/// @dev Unofficial community token, not affiliated with Tobyworld or DebtReliefBot.
contract SevenVirtues is ERC20 {
    /// @param recipient Receives the entire supply of 7,777,111 SEVENV.
    constructor(address recipient) ERC20("Seven Virtues", "SEVENV") {
        _mint(recipient, 7_777_111 * 10 ** decimals());
    }
}
