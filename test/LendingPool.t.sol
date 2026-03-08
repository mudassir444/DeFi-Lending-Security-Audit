// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import {LendingPool} from "../src/LendingPool.sol";
import {InterestRateModel} from "../src/InterestRateModel.sol";

contract LendingPoolTest is Test {
    LendingPool public pool;
    InterestRateModel public rateModel;

    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");
    address public charlie = makeAddr("charlie");

    function setUp() public {
        rateModel = new InterestRateModel();
        pool = new LendingPool(address(rateModel));
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
        vm.deal(charlie, 100 ether);
    }

    // ═══════════════ DEPLOYMENT TESTS ═══════════════

    function test_deployment_setsOwner() public view {
        assertEq(pool.owner(), address(this));
    }

    function test_deployment_setsModel() public view {
        assertEq(address(pool.interestRateModel()), address(rateModel));
    }

    function test_deployment_initIndex() public view {
        assertEq(pool.borrowIndex(), 1e18);
    }

    function test_deployment_revertsZeroAddr() public {
        vm.expectRevert("LendingPool: zero address");
        new LendingPool(address(0));
    }

    // ═══════════════ DEPOSIT TESTS ═══════════════

    function test_deposit_success() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        assertEq(pool.getUserDeposit(alice), 10 ether);
        assertEq(pool.totalDeposits(), 10 ether);
    }

    function test_deposit_multipleDeposits() public {
        vm.prank(alice);
        pool.deposit{value: 5 ether}();
        vm.prank(alice);
        pool.deposit{value: 3 ether}();
        assertEq(pool.getUserDeposit(alice), 8 ether);
    }

    function test_deposit_multipleUsers() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        vm.prank(bob);
        pool.deposit{value: 20 ether}();
        assertEq(pool.totalDeposits(), 30 ether);
    }

    function test_deposit_revertsOnBelowMinimum() public {
        vm.prank(alice);
        vm.expectRevert("LendingPool: below minimum deposit");
        pool.deposit{value: 0.001 ether}();
    }

    // ═══════════════ WITHDRAW TESTS ═══════════════

    function test_withdraw_success() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        uint256 bal = alice.balance;
        vm.prank(alice);
        pool.withdraw(5 ether);
        assertEq(pool.getUserDeposit(alice), 5 ether);
        assertEq(alice.balance, bal + 5 ether);
    }

    function test_withdraw_full() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        vm.prank(alice);
        pool.withdraw(10 ether);
        assertEq(pool.getUserDeposit(alice), 0);
    }

    function test_withdraw_revertsZero() public {
        vm.prank(alice);
        vm.expectRevert("LendingPool: zero amount");
        pool.withdraw(0);
    }

    function test_withdraw_revertsInsufficient() public {
        vm.prank(alice);
        pool.deposit{value: 5 ether}();
        vm.prank(alice);
        vm.expectRevert("LendingPool: insufficient deposit");
        pool.withdraw(10 ether);
    }

    // ═══════════════ BORROW TESTS ═══════════════

    function test_borrow_success() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        uint256 bal = alice.balance;
        vm.prank(alice);
        pool.borrow(3 ether);
        assertEq(pool.getUserBorrow(alice), 3 ether);
        assertEq(alice.balance, bal + 3 ether);
    }

    function test_borrow_revertsInsufficientCollateral() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        vm.prank(alice);
        vm.expectRevert("LendingPool: insufficient collateral");
        pool.borrow(8 ether);
    }

    function test_borrow_revertsZero() public {
        vm.prank(alice);
        vm.expectRevert("LendingPool: zero amount");
        pool.borrow(0);
    }

    function test_borrow_revertsInsuffLiquidity() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        vm.prank(alice);
        vm.expectRevert("LendingPool: insufficient liquidity");
        pool.borrow(20 ether);
    }

    // ═══════════════ REPAY TESTS ═══════════════

    function test_repay_full() public {
        vm.startPrank(alice);
        pool.deposit{value: 10 ether}();
        pool.borrow(3 ether);
        pool.repay{value: 3 ether}();
        vm.stopPrank();
        assertEq(pool.getUserBorrow(alice), 0);
    }

    function test_repay_partial() public {
        vm.startPrank(alice);
        pool.deposit{value: 10 ether}();
        pool.borrow(3 ether);
        pool.repay{value: 1 ether}();
        vm.stopPrank();
        assertEq(pool.getUserBorrow(alice), 2 ether);
    }

    function test_repay_excessRefund() public {
        vm.startPrank(alice);
        pool.deposit{value: 10 ether}();
        pool.borrow(3 ether);
        uint256 bal = alice.balance;
        pool.repay{value: 5 ether}();
        vm.stopPrank();
        assertEq(alice.balance, bal - 3 ether);
        assertEq(pool.getUserBorrow(alice), 0);
    }

    function test_repay_revertsZero() public {
        vm.prank(alice);
        vm.expectRevert("LendingPool: zero repayment");
        pool.repay{value: 0}();
    }

    function test_repay_revertsNoBorrow() public {
        vm.prank(alice);
        vm.expectRevert("LendingPool: no outstanding borrow");
        pool.repay{value: 1 ether}();
    }

    // ═══════════════ HEALTH FACTOR TESTS ═══════════════

    function test_hf_noDebt() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        assertEq(pool.healthFactor(alice), type(uint256).max);
    }

    function test_hf_healthy() public {
        vm.startPrank(alice);
        pool.deposit{value: 10 ether}();
        pool.borrow(3 ether);
        vm.stopPrank();
        assertGt(pool.healthFactor(alice), 1e18);
    }

    // ═══════════════ LIQUIDATION TESTS ═══════════════

    function test_liq_revertsOnHealthy() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        vm.prank(alice);
        pool.borrow(3 ether);
        vm.prank(bob);
        vm.expectRevert("LendingPool: position is healthy");
        pool.liquidate{value: 1 ether}(alice);
    }

    function test_liq_revertsSelf() public {
        vm.prank(alice);
        vm.expectRevert("LendingPool: cannot self-liquidate");
        pool.liquidate{value: 1 ether}(alice);
    }

    // ═══════════════ INTEREST ACCRUAL ═══════════════

    function test_interest_increaseBorrows() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        vm.prank(alice);
        pool.borrow(5 ether);
        uint256 before = pool.totalBorrows();
        vm.warp(block.timestamp + 365.25 days);
        pool.accrueInterest();
        assertGt(pool.totalBorrows(), before);
    }

    function test_interest_noOpZeroBorrows() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        uint256 idx = pool.borrowIndex();
        vm.warp(block.timestamp + 365.25 days);
        pool.accrueInterest();
        assertEq(pool.borrowIndex(), idx);
    }

    // ═══════════════ ACCESS CONTROL ═══════════════

    function test_admin_onlyOwnerReserves() public {
        vm.prank(alice);
        vm.expectRevert("LendingPool: caller is not owner");
        pool.withdrawReserves(1 ether, alice);
    }

    function test_admin_onlyOwnerSetModel() public {
        vm.prank(alice);
        vm.expectRevert("LendingPool: caller is not owner");
        pool.setInterestRateModel(address(rateModel));
    }

    // ═══════════════ INTEGRATION ═══════════════

    function test_fullLoanLifecycle() public {
        vm.prank(alice);
        pool.deposit{value: 10 ether}();
        vm.prank(alice);
        pool.borrow(4 ether);

        // Advance 30 days so interest accrues
        vm.warp(block.timestamp + 30 days);

        // Over-repay generously — the pool refunds any excess automatically
        // This mirrors real DeFi usage where users send slightly more to ensure
        // full clearance despite rounding from the borrow index update inside repay()
        vm.startPrank(alice);
        pool.repay{value: 5 ether}(); // 4 ETH principal + up to 1 ETH interest buffer

        // Borrow should be fully cleared (near-zero)
        assertLt(pool.getUserBorrow(alice), 0.01 ether, "Residual borrow should be dust only");

        // If any dust remains, repay it
        uint256 dustDebt = pool.getUserBorrow(alice);
        if (dustDebt > 0) {
            pool.repay{value: dustDebt + 1}();
        }

        // Withdraw all remaining deposit
        uint256 dep = pool.getUserDeposit(alice);
        pool.withdraw(dep);
        vm.stopPrank();

        assertEq(pool.getUserDeposit(alice), 0, "Alice's deposit should be fully withdrawn");
        assertEq(pool.getUserBorrow(alice), 0, "Alice's borrow should be fully repaid");
    }

    // ═══════════════ FUZZ TESTS ═══════════════

    function testFuzz_deposit(uint256 amount) public {
        amount = bound(amount, 0.01 ether, 50 ether);
        vm.prank(alice);
        pool.deposit{value: amount}();
        assertEq(pool.getUserDeposit(alice), amount);
    }

    function testFuzz_withdrawNeverExceeds(uint256 dep, uint256 w) public {
        dep = bound(dep, 0.01 ether, 50 ether);
        w = bound(w, 1, dep);
        vm.prank(alice);
        pool.deposit{value: dep}();
        vm.prank(alice);
        pool.withdraw(w);
        assertEq(pool.getUserDeposit(alice), dep - w);
    }
}
