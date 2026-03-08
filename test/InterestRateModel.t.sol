// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import {InterestRateModel} from "../src/InterestRateModel.sol";
import {WadRayMath} from "../src/libraries/WadRayMath.sol";

/**
 * @title InterestRateModelTest
 * @notice Comprehensive test suite for the interest rate model.
 * @dev Validates rate calculations across the full utilization spectrum,
 *      edge cases, and precision boundaries.
 */
contract InterestRateModelTest is Test {
    using WadRayMath for uint256;

    InterestRateModel public model;

    // ══════════════════════════════════════════════════════════════════
    //                          SETUP
    // ══════════════════════════════════════════════════════════════════

    function setUp() public {
        model = new InterestRateModel();
    }

    // ══════════════════════════════════════════════════════════════════
    //                    UTILIZATION RATE TESTS
    // ══════════════════════════════════════════════════════════════════

    function test_utilizationRate_zeroDeposits() public view {
        uint256 util = model.utilizationRate(0, 0);
        assertEq(util, 0, "Utilization should be 0 when no deposits");
    }

    function test_utilizationRate_zeroBorrows() public view {
        uint256 util = model.utilizationRate(100e18, 0);
        assertEq(util, 0, "Utilization should be 0 when no borrows");
    }

    function test_utilizationRate_halfUtilized() public view {
        uint256 util = model.utilizationRate(100e18, 50e18);
        assertEq(util, 0.50e18, "Utilization should be 50%");
    }

    function test_utilizationRate_fullyUtilized() public view {
        uint256 util = model.utilizationRate(100e18, 100e18);
        assertEq(util, 1e18, "Utilization should be 100%");
    }

    function test_utilizationRate_atKink() public view {
        uint256 util = model.utilizationRate(100e18, 80e18);
        assertEq(util, 0.80e18, "Utilization should be at kink (80%)");
    }

    // ══════════════════════════════════════════════════════════════════
    //                    BORROW RATE TESTS
    // ══════════════════════════════════════════════════════════════════

    function test_borrowRate_zeroUtilization() public view {
        uint256 rate = model.getBorrowRate(100e18, 0);
        assertEq(rate, 0.02e18, "Borrow rate at 0% util should be base rate (2%)");
    }

    function test_borrowRate_belowKink() public view {
        // At 40% utilization: 2% + (40% * 4%) = 2% + 1.6% = 3.6%
        uint256 rate = model.getBorrowRate(100e18, 40e18);
        assertEq(rate, 0.036e18, "Borrow rate at 40% util should be 3.6%");
    }

    function test_borrowRate_atKink() public view {
        // At 80% utilization: 2% + (80% * 4%) = 2% + 3.2% = 5.2%
        uint256 rate = model.getBorrowRate(100e18, 80e18);
        assertEq(rate, 0.052e18, "Borrow rate at kink (80%) should be 5.2%");
    }

    function test_borrowRate_aboveKink() public view {
        // At 90% utilization: 2% + (80% * 4%) + ((90% - 80%) * 300%) = 2% + 3.2% + 30% = 35.2%
        uint256 rate = model.getBorrowRate(100e18, 90e18);
        assertEq(rate, 0.352e18, "Borrow rate at 90% util should be 35.2%");
    }

    function test_borrowRate_fullUtilization() public view {
        // At 100%: 2% + (80% * 4%) + ((100% - 80%) * 300%) = 2% + 3.2% + 60% = 65.2%
        uint256 rate = model.getBorrowRate(100e18, 100e18);
        assertEq(rate, 0.652e18, "Borrow rate at 100% util should be 65.2%");
    }

    // ══════════════════════════════════════════════════════════════════
    //                    SUPPLY RATE TESTS
    // ══════════════════════════════════════════════════════════════════

    function test_supplyRate_zeroUtilization() public view {
        uint256 rate = model.getSupplyRate(100e18, 0);
        assertEq(rate, 0, "Supply rate at 0% util should be 0");
    }

    function test_supplyRate_lessThanBorrowRate() public view {
        uint256 supplyRate = model.getSupplyRate(100e18, 50e18);
        uint256 borrowRate = model.getBorrowRate(100e18, 50e18);
        assertLt(supplyRate, borrowRate, "Supply rate should be less than borrow rate");
    }

    function test_supplyRate_accountsForReserveFactor() public view {
        // supplyRate = borrowRate * utilization * (1 - reserveFactor)
        uint256 totalDeposits = 100e18;
        uint256 totalBorrows = 50e18;

        uint256 borrowRate = model.getBorrowRate(totalDeposits, totalBorrows);
        uint256 util = model.utilizationRate(totalDeposits, totalBorrows);
        uint256 expectedSupply = borrowRate.wadMul(util).wadMul(0.90e18); // 1 - 10% reserve

        uint256 actualSupply = model.getSupplyRate(totalDeposits, totalBorrows);
        assertEq(actualSupply, expectedSupply, "Supply rate should account for reserve factor");
    }

    // ══════════════════════════════════════════════════════════════════
    //                    FUZZ TESTS
    // ══════════════════════════════════════════════════════════════════

    function testFuzz_borrowRate_monotonicallyIncreasing(uint256 util1, uint256 util2) public view {
        // Bound utilization between 0% and 100%
        util1 = bound(util1, 0, 100e18);
        util2 = bound(util2, util1, 100e18);

        uint256 totalDeposits = 100e18;

        uint256 rate1 = model.getBorrowRate(totalDeposits, util1);
        uint256 rate2 = model.getBorrowRate(totalDeposits, util2);

        assertGe(rate2, rate1, "Borrow rate should increase with utilization");
    }

    function testFuzz_utilizationRate_bounded(uint256 deposits, uint256 borrows) public view {
        deposits = bound(deposits, 1e18, 1000000e18);
        borrows = bound(borrows, 0, deposits); // borrows <= deposits

        uint256 util = model.utilizationRate(deposits, borrows);
        assertLe(util, 1e18, "Utilization should never exceed 100%");
    }

    function testFuzz_supplyRate_neverExceedsBorrowRate(uint256 borrows) public view {
        uint256 totalDeposits = 100e18;
        borrows = bound(borrows, 0, totalDeposits);

        uint256 supplyRate = model.getSupplyRate(totalDeposits, borrows);
        uint256 borrowRate = model.getBorrowRate(totalDeposits, borrows);

        assertLe(supplyRate, borrowRate, "Supply rate should never exceed borrow rate");
    }

    // ══════════════════════════════════════════════════════════════════
    //                    EDGE CASE TESTS
    // ══════════════════════════════════════════════════════════════════

    function test_borrowRate_dustAmounts() public view {
        // Very small amounts should still produce valid rates
        uint256 rate = model.getBorrowRate(1, 1);
        assertGt(rate, 0, "Rate should be valid even for dust amounts");
    }

    function test_borrowRate_largeAmounts() public view {
        // Very large amounts (whale positions)
        uint256 rate = model.getBorrowRate(1000000e18, 500000e18);
        assertGt(rate, model.BASE_RATE(), "Rate should exceed base rate with borrows");
    }

    function test_constants_areValid() public view {
        assertEq(model.BASE_RATE(), 0.02e18, "Base rate should be 2%");
        assertEq(model.SLOPE_1(), 0.04e18, "Slope 1 should be 4%");
        assertEq(model.SLOPE_2(), 3.00e18, "Slope 2 should be 300%");
        assertEq(model.KINK(), 0.80e18, "Kink should be at 80%");
        assertEq(model.RESERVE_FACTOR(), 0.10e18, "Reserve factor should be 10%");
    }
}
