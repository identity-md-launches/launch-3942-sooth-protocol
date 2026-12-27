// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {SoothToken} from "../../src/SoothToken.sol";

abstract contract TokenTestBase is Test {
    // Independent of the implementation constant: catches supply/decimal mistakes.
    uint256 internal constant SUPPLY = 1_000_000_000_000_000_000_000_000_000;

    SoothToken internal token;
    address internal alice;
    address internal bob;
    address internal spender;

    function setUp() public virtual {
        alice = makeAddr("alice");
        bob = makeAddr("bob");
        spender = makeAddr("spender");
        token = new SoothToken();
    }
}
