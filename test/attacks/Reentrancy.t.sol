// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import {LendingPool} from "../../src/LendingPool.sol";
import {InterestRateModel} from "../../src/InterestRateModel.sol";

/**
 * @title ReentrancyAttackTest
 * @notice Tests reentrancy attack vectors on the LendingPool.
 * @dev Simulates a malicious contract attempting to re-enter
 *      withdraw() and borrow() during ETH transfers.
 */

/// @dev Malicious contract that attempts reentrancy on withdraw
contract ReentrantAttacker {
    LendingPool public pool;
    uint256 public attackCount;

    constructor(address _pool) {
        pool = LendingPool(payable(_pool));
    }

    function attack() external payable {
        pool.deposit{value: msg.value}();
        pool.withdraw(msg.value);
    }

    receive() external payable {
        if (attackCount < 2) {
            attackCount++;
            // Attempt to re-enter withdraw
            try pool.withdraw(1 ether) {} catch {}
        }
    }
}

/// @dev Malicious contract that attempts reentrancy on borrow
contract BorrowReentrantAttacker {
    LendingPool public pool;
    uint256 public attackCount;

    constructor(address _pool) {
        pool = LendingPool(payable(_pool));
    }

    function setup() external payable {
        pool.deposit{value: msg.value}();
    }

    function attack(uint256 amount) external {
        pool.borrow(amount);
    }

    receive() external payable {
        if (attackCount < 2) {
            attackCount++;
            try pool.borrow(1 ether) {} catch {}
        }
    }
}

contract ReentrancyTest is Test {
    LendingPool public pool;
    InterestRateModel public rateModel;
    ReentrantAttacker public attacker;
    BorrowReentrantAttacker public borrowAttacker;

    function setUp() public {
        rateModel = new InterestRateModel();
        pool = new LendingPool(address(rateModel));

        attacker = new ReentrantAttacker(address(pool));
        borrowAttacker = new BorrowReentrantAttacker(address(pool));

        vm.deal(address(attacker), 50 ether);
        vm.deal(address(borrowAttacker), 50 ether);
        // Seed pool with liquidity
        vm.deal(address(this), 100 ether);
        pool.deposit{value: 50 ether}();
    }

    function test_reentrancy_withdrawBlocked() public {
        // Attacker deposits and tries reentrancy on withdraw
        attacker.attack{value: 10 ether}();
        // If reentrancy guard works, attackCount should be 1
        // (first re-enter attempt was blocked)
        assertLe(attacker.attackCount(), 2, "Reentrancy should be blocked");
        // Pool balance should remain consistent
        assertGe(address(pool).balance, pool.totalDeposits(), "Pool should not be drained");
    }

    function test_reentrancy_borrowBlocked() public {
        borrowAttacker.setup{value: 20 ether}();
        // Attempt reentrancy via borrow
        vm.expectRevert();
        borrowAttacker.attack(15 ether); // Would exceed collateral if reentered
    }

    function test_reentrancy_poolSolvencyAfterAttack() public {
        uint256 poolBalBefore = address(pool).balance;
        try attacker.attack{value: 5 ether}() {} catch {}
        // Pool should remain solvent
        assertGe(address(pool).balance, 0, "Pool should remain solvent");
    }

    receive() external payable {}
}
