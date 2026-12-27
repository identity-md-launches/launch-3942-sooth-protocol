// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {SoothToken} from "../src/SoothToken.sol";
import {TokenTestBase} from "./helpers/TokenTestBase.sol";

/// @dev A real intermediate caller lets the tests distinguish msg.sender from tx.origin.
contract SoothSpenderFixture {
    function spend(SoothToken token, address owner, address recipient, uint256 amount) external returns (bool) {
        return token.transferFrom(owner, recipient, amount);
    }
}

/// forge-config: default.fuzz.runs = 1024
contract SoothTokenSequencesTest is TokenTestBase {
    function test_maximumMinusOneAllowanceIsFiniteAcrossRepeatedSpends() public {
        uint256 approval = type(uint256).max - 1;
        token.approve(spender, approval);
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), alice, 1));
        assertEq(token.allowance(address(this), spender), approval - 1);

        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), bob, SUPPLY - 1));
        assertEq(token.allowance(address(this), spender), approval - SUPPLY);
        assertEq(token.balanceOf(alice), 1);
        assertEq(token.balanceOf(bob), SUPPLY - 1);
        assertEq(token.balanceOf(address(this)), 0);

        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, address(this), 0, 1));
        token.transferFrom(address(this), alice, 1);
        assertEq(token.allowance(address(this), spender), approval - SUPPLY);
        assertEq(token.balanceOf(alice), 1);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_infiniteApprovalCanBeReducedAndRevokedAfterUse() public {
        token.transfer(alice, 9);
        vm.prank(alice);
        token.approve(spender, type(uint256).max);
        vm.prank(spender);
        assertTrue(token.transferFrom(alice, bob, 1));
        assertEq(token.allowance(alice, spender), type(uint256).max);

        vm.expectEmit(true, true, false, true, address(token));
        emit IERC20.Approval(alice, spender, 2);
        vm.prank(alice);
        assertTrue(token.approve(spender, 2));
        vm.prank(spender);
        assertTrue(token.transferFrom(alice, bob, 1));
        assertEq(token.allowance(alice, spender), 1);

        vm.prank(alice);
        token.approve(spender, 0);
        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, 0, 1));
        token.transferFrom(alice, bob, 1);
        assertEq(token.allowance(alice, spender), 0);
        assertEq(token.balanceOf(alice), 7);
        assertEq(token.balanceOf(bob), 2);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_spentAllowanceDoesNotRegenerateWhenTokensReturn() public {
        token.approve(spender, 3);
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), alice, 3));
        vm.prank(alice);
        assertTrue(token.transfer(address(this), 3));

        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, 0, 1));
        token.transferFrom(address(this), alice, 1);
        assertEq(token.allowance(address(this), spender), 0);
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.balanceOf(alice), 0);
    }

    function test_failedSpendCanBeRetriedAfterFundingWithoutReapproval() public {
        vm.prank(alice);
        token.approve(spender, 7);
        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, 0, 7));
        token.transferFrom(alice, bob, 7);
        assertEq(token.allowance(alice, spender), 7);
        assertEq(token.balanceOf(bob), 0);

        token.transfer(alice, 7);
        vm.prank(spender);
        assertTrue(token.transferFrom(alice, bob, 7));
        assertEq(token.allowance(alice, spender), 0);
        assertEq(token.balanceOf(alice), 0);
        assertEq(token.balanceOf(bob), 7);
        assertEq(token.balanceOf(address(this)), SUPPLY - 7);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_invalidRecipientDoesNotConsumeReusableApproval() public {
        token.approve(spender, 7);
        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        token.transferFrom(address(this), address(0), 7);
        assertEq(token.allowance(address(this), spender), 7);

        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), bob, 7));
        assertEq(token.allowance(address(this), spender), 0);
        assertEq(token.balanceOf(address(this)), SUPPLY - 7);
        assertEq(token.balanceOf(bob), 7);
        assertEq(token.balanceOf(address(0)), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_allowanceIsCheckedForImmediateCallerNotTransactionOrigin() public {
        SoothSpenderFixture forwarder = new SoothSpenderFixture();
        token.approve(spender, 9);

        vm.prank(spender, spender);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, address(forwarder), 0, 9)
        );
        forwarder.spend(token, address(this), alice, 9);
        assertEq(token.allowance(address(this), spender), 9);
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.balanceOf(alice), 0);

        token.approve(address(forwarder), 9);
        vm.prank(bob, bob);
        assertTrue(forwarder.spend(token, address(this), alice, 9));
        assertEq(token.allowance(address(this), address(forwarder)), 0);
        assertEq(token.allowance(address(this), spender), 9);
        assertEq(token.balanceOf(address(this)), SUPPLY - 9);
        assertEq(token.balanceOf(alice), 9);
        assertEq(token.balanceOf(bob), 0);
    }

    function test_transferDoesNotMoveTheSendersApprovalToTheRecipient() public {
        token.approve(spender, 10);
        token.transfer(alice, SUPPLY);
        assertEq(token.allowance(address(this), spender), 10);
        assertEq(token.allowance(alice, spender), 0);

        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, 0, 1));
        token.transferFrom(alice, bob, 1);
        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, address(this), 0, 1));
        token.transferFrom(address(this), bob, 1);
        assertEq(token.allowance(address(this), spender), 10);
        assertEq(token.balanceOf(alice), SUPPLY);
        assertEq(token.balanceOf(bob), 0);
        assertEq(token.balanceOf(address(this)), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_oneBaseUnitCanBeTransferredSpentAndReturned() public {
        assertTrue(token.transfer(alice, 1));
        assertEq(token.balanceOf(alice), 1);
        vm.prank(alice);
        token.approve(spender, 1);
        vm.prank(spender);
        assertTrue(token.transferFrom(alice, bob, 1));
        assertEq(token.balanceOf(alice), 0);
        assertEq(token.balanceOf(bob), 1);
        assertEq(token.allowance(alice, spender), 0);
        vm.prank(bob);
        assertTrue(token.transfer(address(this), 1));
        assertEq(token.balanceOf(bob), 0);
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_ownerSpenderAndRecipientCanAllBeTheSameAccount() public {
        token.approve(address(this), SUPPLY);
        assertTrue(token.transferFrom(address(this), address(this), SUPPLY));
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.allowance(address(this), address(this)), 0);
        assertEq(token.totalSupply(), SUPPLY);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, address(this), 0, 1));
        token.transferFrom(address(this), address(this), 1);
        assertEq(token.balanceOf(address(this)), SUPPLY);
    }

    function test_zeroDelegatedTransferToZeroFailsWithInfiniteApproval() public {
        token.approve(spender, type(uint256).max);
        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        token.transferFrom(address(this), address(0), 0);
        assertEq(token.allowance(address(this), spender), type(uint256).max);
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.balanceOf(address(0)), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function testFuzz_splitTransfersEqualASingleTransfer(uint256 amount, uint256 first) public {
        amount = bound(amount, 0, SUPPLY);
        first = bound(first, 0, amount);
        SoothToken split = new SoothToken();
        assertTrue(token.transfer(alice, amount));
        assertTrue(split.transfer(alice, first));
        assertTrue(split.transfer(alice, amount - first));
        assertEq(split.balanceOf(alice), token.balanceOf(alice));
        assertEq(split.balanceOf(address(this)), token.balanceOf(address(this)));
        assertEq(split.totalSupply(), token.totalSupply());
        assertEq(split.totalSupply(), SUPPLY);
    }

    function testFuzz_delegatedTransferMatchesDirectTransfer(uint256 amount, uint256 approval) public {
        amount = bound(amount, 1, SUPPLY);
        approval = bound(approval, amount, type(uint256).max - 1);
        SoothToken direct = new SoothToken();
        token.approve(spender, approval);
        direct.approve(spender, approval);
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), alice, amount));
        assertTrue(direct.transfer(alice, amount));
        assertEq(token.balanceOf(alice), direct.balanceOf(alice));
        assertEq(token.balanceOf(address(this)), direct.balanceOf(address(this)));
        assertEq(token.allowance(address(this), spender), approval - amount);
        assertEq(direct.allowance(address(this), spender), approval);
        assertEq(token.totalSupply(), SUPPLY);
        assertEq(direct.totalSupply(), SUPPLY);
    }

    function testFuzz_delegatedSelfTransferOnlyConsumesAllowance(uint256 balance, uint256 approval, uint256 amount)
        public
    {
        balance = bound(balance, 0, SUPPLY);
        amount = bound(amount, 0, balance < approval ? balance : approval);
        token.transfer(alice, balance);
        vm.prank(alice);
        token.approve(spender, approval);
        vm.prank(spender);
        assertTrue(token.transferFrom(alice, alice, amount));
        assertEq(token.balanceOf(alice), balance);
        assertEq(token.balanceOf(address(this)), SUPPLY - balance);
        assertEq(token.balanceOf(spender), 0);
        assertEq(token.allowance(alice, spender), approval == type(uint256).max ? approval : approval - amount);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function testFuzz_invalidRecipientPreservesAnyAllowance(uint256 approval, uint256 amount) public {
        amount = bound(amount, 0, approval);
        token.approve(spender, approval);
        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        token.transferFrom(address(this), address(0), amount);
        assertEq(token.allowance(address(this), spender), approval);
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.balanceOf(address(0)), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function testFuzz_cumulativeSpendingCannotExceedReducedApproval(uint256 budget, uint256 first) public {
        budget = bound(budget, 1, SUPPLY);
        first = bound(first, 0, budget);
        token.approve(spender, type(uint256).max);
        token.approve(spender, budget);
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), alice, first));
        assertEq(token.allowance(address(this), spender), budget - first);
        vm.prank(spender);
        assertTrue(token.transferFrom(address(this), bob, budget - first));
        assertEq(token.allowance(address(this), spender), 0);

        vm.prank(spender);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, 0, 1));
        token.transferFrom(address(this), alice, 1);
        assertEq(token.allowance(address(this), spender), 0);
        assertEq(token.balanceOf(address(this)), SUPPLY - budget);
        assertEq(token.balanceOf(alice), first);
        assertEq(token.balanceOf(bob), budget - first);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function testFuzz_roundTripPreservesExistingBalancesAndApprovals(
        uint256 aliceBalance,
        uint256 bobBalance,
        uint256 amount,
        uint256 approval
    ) public {
        aliceBalance = bound(aliceBalance, 1, SUPPLY);
        bobBalance = bound(bobBalance, 0, SUPPLY - aliceBalance);
        amount = bound(amount, 1, aliceBalance);
        token.transfer(alice, aliceBalance);
        token.transfer(bob, bobBalance);
        vm.prank(alice);
        token.approve(spender, approval);
        vm.prank(bob);
        token.approve(spender, approval);

        vm.prank(alice);
        assertTrue(token.transfer(bob, amount));
        assertEq(token.balanceOf(alice), aliceBalance - amount);
        assertEq(token.balanceOf(bob), bobBalance + amount);
        vm.prank(bob);
        assertTrue(token.transfer(alice, amount));
        assertEq(token.balanceOf(alice), aliceBalance);
        assertEq(token.balanceOf(bob), bobBalance);
        assertEq(token.balanceOf(address(this)), SUPPLY - aliceBalance - bobBalance);
        assertEq(token.allowance(alice, spender), approval);
        assertEq(token.allowance(bob, spender), approval);
        assertEq(token.totalSupply(), SUPPLY);
    }
}
