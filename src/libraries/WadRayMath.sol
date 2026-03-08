// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title WadRayMath
 * @notice Fixed-point math library for Wad (18 decimals) and Ray (27 decimals) arithmetic.
 * @dev Provides multiplication and division operations with proper rounding
 *      to avoid precision loss in financial calculations.
 *
 * SECURITY NOTES:
 * - All operations revert on overflow (Solidity 0.8+ default behavior).
 * - Division by zero will revert.
 * - Rounding is half-up to prevent systematic value leakage.
 */
library WadRayMath {
    // ══════════════════════════════════════════════════════════════════
    //                          CONSTANTS
    // ══════════════════════════════════════════════════════════════════

    uint256 internal constant WAD = 1e18;
    uint256 internal constant HALF_WAD = 0.5e18;

    uint256 internal constant RAY = 1e27;
    uint256 internal constant HALF_RAY = 0.5e27;

    uint256 internal constant WAD_RAY_RATIO = 1e9;

    // ══════════════════════════════════════════════════════════════════
    //                       WAD OPERATIONS
    // ══════════════════════════════════════════════════════════════════

    /**
     * @notice Multiply two Wad values with rounding.
     * @param a First operand (Wad).
     * @param b Second operand (Wad).
     * @return result = (a * b + HALF_WAD) / WAD
     */
    function wadMul(uint256 a, uint256 b) internal pure returns (uint256) {
        if (a == 0 || b == 0) return 0;
        return (a * b + HALF_WAD) / WAD;
    }

    /**
     * @notice Divide two Wad values with rounding.
     * @param a Numerator (Wad).
     * @param b Denominator (Wad).
     * @return result = (a * WAD + b / 2) / b
     */
    function wadDiv(uint256 a, uint256 b) internal pure returns (uint256) {
        require(b != 0, "WadRayMath: division by zero");
        return (a * WAD + b / 2) / b;
    }

    // ══════════════════════════════════════════════════════════════════
    //                       RAY OPERATIONS
    // ══════════════════════════════════════════════════════════════════

    /**
     * @notice Multiply two Ray values with rounding.
     * @param a First operand (Ray).
     * @param b Second operand (Ray).
     * @return result = (a * b + HALF_RAY) / RAY
     */
    function rayMul(uint256 a, uint256 b) internal pure returns (uint256) {
        if (a == 0 || b == 0) return 0;
        return (a * b + HALF_RAY) / RAY;
    }

    /**
     * @notice Divide two Ray values with rounding.
     * @param a Numerator (Ray).
     * @param b Denominator (Ray).
     * @return result = (a * RAY + b / 2) / b
     */
    function rayDiv(uint256 a, uint256 b) internal pure returns (uint256) {
        require(b != 0, "WadRayMath: division by zero");
        return (a * RAY + b / 2) / b;
    }

    // ══════════════════════════════════════════════════════════════════
    //                       CONVERSIONS
    // ══════════════════════════════════════════════════════════════════

    /**
     * @notice Convert a Wad value to Ray.
     * @param a Value in Wad (18 decimals).
     * @return Value in Ray (27 decimals).
     */
    function wadToRay(uint256 a) internal pure returns (uint256) {
        return a * WAD_RAY_RATIO;
    }

    /**
     * @notice Convert a Ray value to Wad (truncating precision).
     * @param a Value in Ray (27 decimals).
     * @return Value in Wad (18 decimals).
     */
    function rayToWad(uint256 a) internal pure returns (uint256) {
        return (a + WAD_RAY_RATIO / 2) / WAD_RAY_RATIO;
    }
}
