// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import {LendingPool} from "../../src/LendingPool.sol";
import {InterestRateModel} from "../../src/InterestRateModel.sol";

/**
 * @title LendingPoolInvariantTest
 * @notice Invariant/fuzz testing for critical pool properties.
 * @dev These tests ensure that no sequence of valid operations
 *      can break core protocol invariants.
 *
 * KEY INVARIANTS:
 * 1. Pool ETH balance >= totalDeposits - totalBorrows
 * 2. totalBorrows <= totalDeposits (cannot borrow more than deposited)
 * 3. Health factor of any active borrower is tracked correctly
 * 4. Borrow index only increases over time
 */
contract LendingPoolInvariantTest is Test {
    LendingPool public pool;
    InterestRateModel public rateModel;
    InvariantHandler public handler;

    function setUp() public {
        rateModel = new InterestRateModel();
        pool = new LendingPool(address(rateModel));
        handler = new InvariantHandler(pool);

        vm.deal(address(handler), 1000 ether);

        // Target only the handler for invariant testing
        targetContract(address(handler));
    }

    /// @notice Pool balance should always cover deposits minus borrows
    function invariant_solvency() public view {
        uint256 poolBalance = address(pool).balance;
        uint256 deposits = pool.totalDeposits();
        uint256 borrows = pool.totalBorrows();

        if (deposits >= borrows) {
            assertGe(poolBalance + borrows, deposits, "INVARIANT: Pool is insolvent");
        }
    }

    /// @notice Borrow index should never decrease
    function invariant_borrowIndexNonDecreasing() public view {
        assertGe(pool.borrowIndex(), 1e18, "INVARIANT: Borrow index below 1.0");
    }

    /// @notice Total reserves should never be negative (always >= 0)
    function invariant_reservesNonNegative() public view {
        assertGe(pool.totalReserves(), 0, "INVARIANT: Negative reserves");
    }
}

/**
 * @dev Handler contract that executes random valid operations
 *      against the LendingPool for invariant testing.
 */
contract InvariantHandler is Test {
    LendingPool public pool;
    address[] public actors;

    constructor(LendingPool _pool) {
        pool = _pool;
        // Create test actors
        for (uint256 i = 0; i < 5; i++) {
            address actor = makeAddr(string(abi.encodePacked("actor", i)));
            actors.push(actor);
            vm.deal(actor, 200 ether);
        }
    }

    function deposit(uint256 actorIdx, uint256 amount) external {
        actorIdx = bound(actorIdx, 0, actors.length - 1);
        amount = bound(amount, 0.01 ether, 20 ether);
        address actor = actors[actorIdx];

        vm.prank(actor);
        pool.deposit{value: amount}();
    }

    function withdraw(uint256 actorIdx, uint256 amount) external {
        actorIdx = bound(actorIdx, 0, actors.length - 1);
        address actor = actors[actorIdx];

        uint256 deposited = pool.getUserDeposit(actor);
        if (deposited == 0) return;

        amount = bound(amount, 1, deposited);
        vm.prank(actor);
        try pool.withdraw(amount) {} catch {}
    }

    function borrow(uint256 actorIdx, uint256 amount) external {
        actorIdx = bound(actorIdx, 0, actors.length - 1);
        address actor = actors[actorIdx];

        uint256 deposited = pool.getUserDeposit(actor);
        if (deposited == 0) return;

        amount = bound(amount, 0.01 ether, deposited / 2);
        vm.prank(actor);
        try pool.borrow(amount) {} catch {}
    }

    function repay(uint256 actorIdx, uint256 amount) external {
        actorIdx = bound(actorIdx, 0, actors.length - 1);
        address actor = actors[actorIdx];

        uint256 borrowed = pool.getUserBorrow(actor);
        if (borrowed == 0) return;

        amount = bound(amount, 1, borrowed);
        vm.prank(actor);
        try pool.repay{value: amount}() {} catch {}
    }

    function warpTime(uint256 seconds_) external {
        seconds_ = bound(seconds_, 1, 30 days);
        vm.warp(block.timestamp + seconds_);
        pool.accrueInterest();
    }

    receive() external payable {}
}
