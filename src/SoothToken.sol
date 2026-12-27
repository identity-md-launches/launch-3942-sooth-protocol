// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @title Sooth Protocol (SOOTH)
/// @notice A fixed supply of one billion tokens, with 18 decimals.
/// @dev The immediate deployer receives the entire supply. There are no admin roles,
///      external mint/burn functions, transfer fees, or upgrade mechanisms.
contract SoothToken is ERC20 {
    /// @notice Total supply in the token's smallest units (10^27).
    uint256 public constant INITIAL_SUPPLY = 1_000_000_000 * 10 ** 18;

    constructor() ERC20("Sooth Protocol", "SOOTH") {
        _mint(msg.sender, INITIAL_SUPPLY);
    }
}
