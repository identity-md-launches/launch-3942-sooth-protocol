// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {SoothToken} from "../src/SoothToken.sol";

/// @dev Maintains an independent ledger while exercising mixed successful and failing operations.
contract SoothTokenHandler is Test {
    uint256 internal constant SUPPLY = 1_000_000_000_000_000_000_000_000_000;
    SoothToken public immutable token;
    address[4] public actors;
    mapping(address => uint256) public expectedBalance;
    mapping(address => mapping(address => uint256)) public expectedAllowance;

    constructor() {
        actors[0] = address(this);
        actors[1] = makeAddr("invariant alice");
        actors[2] = makeAddr("invariant bob");
        actors[3] = makeAddr("invariant carol");
        token = new SoothToken();
        expectedBalance[address(this)] = SUPPLY;
    }

    function transfer(uint8 fromSeed, uint8 toSeed, uint256 amountSeed) public {
        address from = actors[fromSeed % 4];
        address to = actors[toSeed % 4];
        uint256 amount = bound(amountSeed, 0, expectedBalance[from]);
        vm.prank(from);
        assertTrue(token.transfer(to, amount));
        expectedBalance[from] -= amount;
        expectedBalance[to] += amount;
    }

    function approve(uint8 ownerSeed, uint8 spenderSeed, uint256 amountSeed) public {
        address owner = actors[ownerSeed % 4];
        address spender = actors[spenderSeed % 4];
        // Approvals are not capped by supply. Exercise both sides of the infinite-allowance sentinel.
        uint256 mode = amountSeed % 5;
        uint256 amount = mode == 0 ? type(uint256).max : mode == 1 ? type(uint256).max - 1 : mode == 2 ? 0 : amountSeed;
        vm.prank(owner);
        assertTrue(token.approve(spender, amount));
        expectedAllowance[owner][spender] = amount;
    }

    function transferFrom(uint8 ownerSeed, uint8 spenderSeed, uint8 toSeed, uint256 amountSeed) public {
        address owner = actors[ownerSeed % 4];
        address spender = actors[spenderSeed % 4];
        address to = actors[toSeed % 4];
        uint256 allowed = expectedAllowance[owner][spender];
        uint256 balance = expectedBalance[owner];
        uint256 amount = bound(amountSeed, 0, balance < allowed ? balance : allowed);
        vm.prank(spender);
        assertTrue(token.transferFrom(owner, to, amount));
        expectedBalance[owner] -= amount;
        expectedBalance[to] += amount;
        if (allowed != type(uint256).max) expectedAllowance[owner][spender] -= amount;
    }

    function rejectOverdraw(uint8 fromSeed, uint8 toSeed) public {
        address from = actors[fromSeed % 4];
        address to = actors[toSeed % 4];
        uint256 balance = expectedBalance[from];
        vm.prank(from);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, from, balance, balance + 1)
        );
        token.transfer(to, balance + 1);
    }

    function rejectExcessAllowance(uint8 ownerSeed, uint8 spenderSeed, uint8 toSeed) public {
        address owner = actors[ownerSeed % 4];
        address spender = actors[spenderSeed % 4];
        address to = actors[toSeed % 4];
        uint256 allowed = expectedAllowance[owner][spender];
        if (allowed == type(uint256).max) return;
        vm.prank(spender);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, allowed, allowed + 1)
        );
        token.transferFrom(owner, to, allowed + 1);
    }

    function rejectZeroRecipient(uint8 ownerSeed, uint8 spenderSeed, uint256 amountSeed) public {
        address owner = actors[ownerSeed % 4];
        address spender = actors[spenderSeed % 4];
        uint256 allowed = expectedAllowance[owner][spender];
        uint256 amount = bound(amountSeed, 0, allowed);
        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        token.transferFrom(owner, address(0), amount);
        // The following invariant also verifies that this failure restored the allowance.
    }

    /// @dev Guarantees a nonzero delegated spend even when random owner/spender pairs lack approval.
    function approveAndSpend(uint8 ownerSeed, uint8 spenderSeed, uint8 toSeed, uint256 amountSeed, bool infinite)
        public
    {
        address owner = actors[_fundedActorIndex(ownerSeed)];
        address spender = actors[spenderSeed % 4];
        address to = actors[toSeed % 4];
        uint256 amount = bound(amountSeed, 1, expectedBalance[owner]);
        uint256 approval = infinite ? type(uint256).max : amount;
        vm.prank(owner);
        assertTrue(token.approve(spender, approval));
        expectedAllowance[owner][spender] = approval;

        vm.prank(spender);
        assertTrue(token.transferFrom(owner, to, amount));
        expectedBalance[owner] -= amount;
        expectedBalance[to] += amount;
        if (!infinite) expectedAllowance[owner][spender] = 0;
    }

    function revokeAndRejectSpend(uint8 ownerSeed, uint8 spenderSeed, uint8 toSeed) public {
        address owner = actors[ownerSeed % 4];
        address spender = actors[spenderSeed % 4];
        address to = actors[toSeed % 4];
        vm.prank(owner);
        assertTrue(token.approve(spender, 0));
        expectedAllowance[owner][spender] = 0;

        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, 0, 1));
        token.transferFrom(owner, to, 1);
    }

    /// @dev Failure occurs after the allowance check; the independent ledger must remain unchanged.
    function rejectApprovedOverdraw(uint8 ownerSeed, uint8 spenderSeed, uint8 toSeed, bool infinite) public {
        address owner = actors[ownerSeed % 4];
        address spender = actors[spenderSeed % 4];
        address to = actors[toSeed % 4];
        uint256 balance = expectedBalance[owner];
        uint256 amount = balance + 1;
        uint256 approval = infinite ? type(uint256).max : amount;
        vm.prank(owner);
        assertTrue(token.approve(spender, approval));
        expectedAllowance[owner][spender] = approval;

        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, owner, balance, amount));
        token.transferFrom(owner, to, amount);
    }

    function rejectZeroSpender(uint8 ownerSeed, uint256 amount) public {
        vm.prank(actors[ownerSeed % 4]);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidSpender.selector, address(0)));
        token.approve(address(0), amount);
    }

    function transferFullBalance(uint8 fromSeed, uint8 toSeed) public {
        uint256 fromIndex = _fundedActorIndex(fromSeed);
        address from = actors[fromIndex];
        address to = actors[(fromIndex + 1 + uint256(toSeed) % 3) % 4];
        uint256 amount = expectedBalance[from];
        vm.prank(from);
        assertTrue(token.transfer(to, amount));
        expectedBalance[from] = 0;
        expectedBalance[to] += amount;
    }

    /// @dev A fee-free forward/reverse transfer must restore both accounts exactly, with no new supply.
    function roundTrip(uint8 fromSeed, uint8 toSeed, uint256 amountSeed) public {
        uint256 fromIndex = _fundedActorIndex(fromSeed);
        address from = actors[fromIndex];
        address to = actors[(fromIndex + 1 + uint256(toSeed) % 3) % 4];
        uint256 amount = bound(amountSeed, 1, expectedBalance[from]);
        vm.prank(from);
        assertTrue(token.transfer(to, amount));
        // Check the intermediate state too: two compensating mistakes must not pass the round trip.
        assertEq(token.balanceOf(from), expectedBalance[from] - amount);
        assertEq(token.balanceOf(to), expectedBalance[to] + amount);
        vm.prank(to);
        assertTrue(token.transfer(from, amount));
        // No ghost updates: the invariant compares the result with the original ledger.
    }

    function _fundedActorIndex(uint8 seed) private view returns (uint256) {
        // Every token stays inside this closed actor set, so at least one actor must be funded.
        for (uint256 i; i < 4; ++i) {
            uint256 index = (uint256(seed) + i) % 4;
            if (expectedBalance[actors[index]] > 0) return index;
        }
        revert("no funded actor in the fixed-supply ledger");
    }
}

/// forge-config: default.invariant.runs = 256
/// forge-config: default.invariant.depth = 128
contract SoothTokenInvariantTest is Test {
    uint256 internal constant SUPPLY = 1_000_000_000_000_000_000_000_000_000;
    SoothTokenHandler internal handler;
    SoothToken internal token;

    function setUp() public {
        handler = new SoothTokenHandler();
        token = handler.token();
        bytes4[] memory selectors = new bytes4[](12);
        selectors[0] = handler.transfer.selector;
        selectors[1] = handler.approve.selector;
        selectors[2] = handler.transferFrom.selector;
        selectors[3] = handler.rejectOverdraw.selector;
        selectors[4] = handler.rejectExcessAllowance.selector;
        selectors[5] = handler.rejectZeroRecipient.selector;
        selectors[6] = handler.approveAndSpend.selector;
        selectors[7] = handler.revokeAndRejectSpend.selector;
        selectors[8] = handler.rejectApprovedOverdraw.selector;
        selectors[9] = handler.rejectZeroSpender.selector;
        selectors[10] = handler.transferFullBalance.selector;
        selectors[11] = handler.roundTrip.selector;
        targetContract(address(handler));
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
    }

    function invariant_supplyBalancesAndAllowancesMatchIndependentLedger() public view {
        uint256 sum;
        for (uint256 i; i < 4; ++i) {
            address owner = handler.actors(i);
            uint256 balance = token.balanceOf(owner);
            sum += balance;
            assertEq(balance, handler.expectedBalance(owner));
            assertEq(token.allowance(owner, address(0)), 0);
            for (uint256 j; j < 4; ++j) {
                address spender = handler.actors(j);
                assertEq(token.allowance(owner, spender), handler.expectedAllowance(owner, spender));
            }
        }
        assertEq(sum, SUPPLY);
        assertEq(token.totalSupply(), SUPPLY);
        assertEq(token.balanceOf(address(0)), 0);
        assertEq(token.balanceOf(address(token)), 0);
        assertEq(token.name(), "Sooth Protocol");
        assertEq(token.symbol(), "SOOTH");
        assertEq(token.decimals(), 18);
    }
}
