// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IInterestRateModel
 * @notice Interface for the interest rate calculation model.
 * @dev Implements a utilization-based interest rate curve with a kink point.
 */
interface IInterestRateModel {
    /**
     * @notice Calculate the current borrow rate based on pool utilization.
     * @param totalDeposits Total ETH deposited in the pool.
     * @param totalBorrows Total ETH borrowed from the pool.
     * @return The annualized borrow rate (scaled by 1e18).
     */
    function getBorrowRate(uint256 totalDeposits, uint256 totalBorrows) external view returns (uint256);

    /**
     * @notice Calculate the current supply (deposit) rate.
     * @param totalDeposits Total ETH deposited in the pool.
     * @param totalBorrows Total ETH borrowed from the pool.
     * @return The annualized supply rate (scaled by 1e18).
     */
    function getSupplyRate(uint256 totalDeposits, uint256 totalBorrows) external view returns (uint256);

    /**
     * @notice Calculate pool utilization rate.
     * @param totalDeposits Total ETH deposited in the pool.
     * @param totalBorrows Total ETH borrowed from the pool.
     * @return The utilization rate (scaled by 1e18).
     */
    function utilizationRate(uint256 totalDeposits, uint256 totalBorrows) external pure returns (uint256);
}
