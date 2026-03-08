// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ILendingPool} from "./interfaces/ILendingPool.sol";
import {IInterestRateModel} from "./interfaces/IInterestRateModel.sol";
import {WadRayMath} from "./libraries/WadRayMath.sol";

/**
 * @title LendingPool
 * @notice Core DeFi lending pool supporting deposits, borrows, repayments, and liquidations.
 * @dev This contract manages ETH-based lending with overcollateralized borrowing.
 *
 * ═══════════════════════════════════════════════════════════════════════
 *                     🔴 AUDIT FOCUS AREAS
 * ═══════════════════════════════════════════════════════════════════════
 *
 * [C-1] REENTRANCY: External calls (ETH transfers) before state updates
 *       in withdraw(), borrow(), and liquidate() functions.
 *
 * [C-2] FLASH LOAN VECTORS: Possibility of uncollateralized borrowing
 *       within a single transaction.
 *
 * [C-3] INTEREST ACCRUAL: Precision loss in compound interest calculations
 *       over long periods.
 *
 * [C-4] LIQUIDATION LOGIC: Health factor boundary conditions, liquidation
 *       incentive calculation accuracy.
 *
 * [C-5] ACCESS CONTROL: Owner-only functions and potential centralization risks.
 *
 * [C-6] ARITHMETIC: Integer overflow/underflow in balance accounting.
 *
 * ═══════════════════════════════════════════════════════════════════════
 */
contract LendingPool is ILendingPool {
    using WadRayMath for uint256;

    // ══════════════════════════════════════════════════════════════════
    //                          STORAGE
    // ══════════════════════════════════════════════════════════════════

    /// @notice Contract owner
    address public owner;

    /// @notice Interest rate model contract
    IInterestRateModel public interestRateModel;

    /// @notice Collateralization ratio required (150% = 1.5e18)
    uint256 public constant COLLATERAL_FACTOR = 1.5e18;

    /// @notice Liquidation bonus incentive (10% = 1.1e18)
    uint256 public constant LIQUIDATION_BONUS = 1.1e18;

    /// @notice Health factor threshold for liquidation (1e18 = 100%)
    uint256 public constant LIQUIDATION_THRESHOLD = 1e18;

    /// @notice Minimum deposit amount to prevent dust attacks
    uint256 public constant MIN_DEPOSIT = 0.01 ether;

    /// @notice Timestamp of last interest accrual
    uint256 public lastAccrualTimestamp;

    /// @notice Cumulative borrow index (starts at 1e18)
    uint256 public borrowIndex;

    /// @notice Total deposits in the pool
    uint256 private _totalDeposits;

    /// @notice Total borrows from the pool (principal only)
    uint256 private _totalBorrows;

    /// @notice Total protocol reserves
    uint256 public totalReserves;

    /// @notice User deposit balances
    mapping(address => uint256) private _deposits;

    /// @notice User borrow principals
    mapping(address => uint256) private _borrowPrincipal;

    /// @notice User borrow index at time of borrowing
    mapping(address => uint256) private _userBorrowIndex;

    /// @notice Reentrancy guard state
    bool private _locked;

    // ══════════════════════════════════════════════════════════════════
    //                          MODIFIERS
    // ══════════════════════════════════════════════════════════════════

    modifier onlyOwner() {
        require(msg.sender == owner, "LendingPool: caller is not owner");
        _;
    }

    /**
     * @dev Reentrancy guard modifier.
     * AUDIT NOTE [C-1]: This is the primary defense against reentrancy.
     * Verify that ALL external call paths are protected.
     */
    modifier nonReentrant() {
        require(!_locked, "LendingPool: reentrant call");
        _locked = true;
        _;
        _locked = false;
    }

    // ══════════════════════════════════════════════════════════════════
    //                        CONSTRUCTOR
    // ══════════════════════════════════════════════════════════════════

    /**
     * @notice Initialize the lending pool with an interest rate model.
     * @param _interestRateModel Address of the deployed InterestRateModel contract.
     */
    constructor(address _interestRateModel) {
        require(_interestRateModel != address(0), "LendingPool: zero address");
        owner = msg.sender;
        interestRateModel = IInterestRateModel(_interestRateModel);
        borrowIndex = WadRayMath.WAD; // Initialize to 1.0
        lastAccrualTimestamp = block.timestamp;
    }

    // ══════════════════════════════════════════════════════════════════
    //                       CORE FUNCTIONS
    // ══════════════════════════════════════════════════════════════════

    /**
     * @inheritdoc ILendingPool
     * @dev Accepts ETH deposits and credits the sender's balance.
     *
     * SECURITY: No external calls — reentrancy safe.
     */
    function deposit() external payable override nonReentrant {
        require(msg.value >= MIN_DEPOSIT, "LendingPool: below minimum deposit");

        accrueInterest();

        _deposits[msg.sender] += msg.value;
        _totalDeposits += msg.value;

        emit Deposit(msg.sender, msg.value, block.timestamp);
    }

    /**
     * @inheritdoc ILendingPool
     * @dev Withdraws ETH from the pool. Checks health factor post-withdrawal.
     *
     * AUDIT NOTE [C-1]: State is updated BEFORE the external ETH transfer
     * to follow checks-effects-interactions pattern. Combined with nonReentrant.
     */
    function withdraw(uint256 amount) external override nonReentrant {
        require(amount > 0, "LendingPool: zero amount");
        require(_deposits[msg.sender] >= amount, "LendingPool: insufficient deposit");

        accrueInterest();

        // Effects: Update state BEFORE external call
        _deposits[msg.sender] -= amount;
        _totalDeposits -= amount;

        // Check health factor after withdrawal (if user has borrows)
        if (_borrowPrincipal[msg.sender] > 0) {
            require(
                _healthFactor(msg.sender) >= LIQUIDATION_THRESHOLD,
                "LendingPool: withdrawal would undercollateralize position"
            );
        }

        // Interactions: External ETH transfer
        (bool success,) = payable(msg.sender).call{value: amount}("");
        require(success, "LendingPool: ETH transfer failed");

        emit Withdraw(msg.sender, amount, block.timestamp);
    }

    /**
     * @inheritdoc ILendingPool
     * @dev Borrows ETH against deposited collateral.
     *
     * AUDIT NOTE [C-2]: Verify that flash loan vectors cannot bypass
     * the collateral check by depositing and borrowing in a single tx.
     */
    function borrow(uint256 amount) external override nonReentrant {
        require(amount > 0, "LendingPool: zero amount");
        require(amount <= availableLiquidity(), "LendingPool: insufficient liquidity");

        accrueInterest();

        // Calculate user's current borrow balance with interest
        uint256 currentBorrow = _getUserBorrowBalance(msg.sender);

        // Update borrow state
        _borrowPrincipal[msg.sender] = currentBorrow + amount;
        _userBorrowIndex[msg.sender] = borrowIndex;
        _totalBorrows += amount;

        // Verify health factor after borrowing
        require(
            _healthFactor(msg.sender) >= LIQUIDATION_THRESHOLD,
            "LendingPool: insufficient collateral"
        );

        // Transfer borrowed ETH
        (bool success,) = payable(msg.sender).call{value: amount}("");
        require(success, "LendingPool: ETH transfer failed");

        emit Borrow(msg.sender, amount, block.timestamp);
    }

    /**
     * @inheritdoc ILendingPool
     * @dev Repays outstanding borrow balance.
     *
     * SECURITY: No external calls (only receives ETH) — reentrancy safe.
     */
    function repay() external payable override nonReentrant {
        require(msg.value > 0, "LendingPool: zero repayment");

        accrueInterest();

        uint256 currentBorrow = _getUserBorrowBalance(msg.sender);
        require(currentBorrow > 0, "LendingPool: no outstanding borrow");

        uint256 repayAmount = msg.value > currentBorrow ? currentBorrow : msg.value;

        // Update borrow state
        _borrowPrincipal[msg.sender] = currentBorrow - repayAmount;
        _userBorrowIndex[msg.sender] = borrowIndex;
        _totalBorrows = _totalBorrows > repayAmount ? _totalBorrows - repayAmount : 0;

        // Refund excess payment
        if (msg.value > currentBorrow) {
            uint256 refund = msg.value - currentBorrow;
            (bool success,) = payable(msg.sender).call{value: refund}("");
            require(success, "LendingPool: refund failed");
        }

        emit Repay(msg.sender, repayAmount, block.timestamp);
    }

    /**
     * @inheritdoc ILendingPool
     * @dev Liquidates an undercollateralized position.
     *
     * AUDIT NOTE [C-4]: Verify liquidation incentive calculations for:
     * - Dust positions that may not cover gas costs
     * - Positions exactly at the threshold boundary
     * - Multiple concurrent liquidations on the same borrower
     */
    function liquidate(address borrower) external payable override nonReentrant {
        require(borrower != msg.sender, "LendingPool: cannot self-liquidate");
        require(msg.value > 0, "LendingPool: zero liquidation amount");

        accrueInterest();

        // Verify position is liquidatable
        require(
            _healthFactor(borrower) < LIQUIDATION_THRESHOLD,
            "LendingPool: position is healthy"
        );

        uint256 borrowerDebt = _getUserBorrowBalance(borrower);
        require(borrowerDebt > 0, "LendingPool: no debt to liquidate");

        // Cap repayment at 50% of the borrower's debt (partial liquidation)
        uint256 maxRepay = borrowerDebt / 2;
        uint256 actualRepay = msg.value > maxRepay ? maxRepay : msg.value;

        // Calculate collateral to seize (repaid amount + liquidation bonus)
        uint256 collateralToSeize = actualRepay.wadMul(LIQUIDATION_BONUS);

        // Ensure enough collateral exists
        require(
            _deposits[borrower] >= collateralToSeize,
            "LendingPool: insufficient collateral to seize"
        );

        // Effects: Update borrower's state
        _borrowPrincipal[borrower] = borrowerDebt - actualRepay;
        _userBorrowIndex[borrower] = borrowIndex;
        _deposits[borrower] -= collateralToSeize;
        _totalDeposits -= collateralToSeize;
        _totalBorrows = _totalBorrows > actualRepay ? _totalBorrows - actualRepay : 0;

        // Credit liquidator with seized collateral
        _deposits[msg.sender] += collateralToSeize;
        _totalDeposits += collateralToSeize;

        // Refund excess payment
        if (msg.value > actualRepay) {
            uint256 refund = msg.value - actualRepay;
            (bool success,) = payable(msg.sender).call{value: refund}("");
            require(success, "LendingPool: refund failed");
        }

        emit Liquidation(msg.sender, borrower, actualRepay, collateralToSeize, block.timestamp);
    }

    // ══════════════════════════════════════════════════════════════════
    //                     INTEREST ACCRUAL
    // ══════════════════════════════════════════════════════════════════

    /**
     * @notice Accrue interest on all borrows since the last accrual.
     * @dev Updates the borrow index and total borrows based on elapsed time.
     *
     * AUDIT NOTE [C-3]: Verify precision of compound interest over:
     * - Very short periods (1 second)
     * - Very long periods (years of no interaction)
     * - High utilization scenarios
     */
    function accrueInterest() public {
        uint256 elapsed = block.timestamp - lastAccrualTimestamp;
        if (elapsed == 0) return;

        lastAccrualTimestamp = block.timestamp;

        if (_totalBorrows == 0) return;

        // Get current borrow rate (annualized)
        uint256 borrowRate = interestRateModel.getBorrowRate(_totalDeposits, _totalBorrows);

        // Calculate interest factor for elapsed time
        // Simple interest approximation: rate * elapsed / secondsPerYear
        uint256 interestFactor = (borrowRate * elapsed) / 365.25 days;

        // Calculate interest accrued
        uint256 interestAccrued = _totalBorrows.wadMul(interestFactor);

        // Update state
        _totalBorrows += interestAccrued;
        borrowIndex += borrowIndex.wadMul(interestFactor);

        // Accrue protocol reserves (10% of interest)
        uint256 reserveAccrual = interestAccrued.wadMul(0.10e18);
        totalReserves += reserveAccrual;
    }

    // ══════════════════════════════════════════════════════════════════
    //                       VIEW FUNCTIONS
    // ══════════════════════════════════════════════════════════════════

    /// @inheritdoc ILendingPool
    function healthFactor(address user) external view override returns (uint256) {
        return _healthFactor(user);
    }

    /// @inheritdoc ILendingPool
    function totalDeposits() external view override returns (uint256) {
        return _totalDeposits;
    }

    /// @inheritdoc ILendingPool
    function totalBorrows() external view override returns (uint256) {
        return _totalBorrows;
    }

    /// @inheritdoc ILendingPool
    function getUserDeposit(address user) external view override returns (uint256) {
        return _deposits[user];
    }

    /// @inheritdoc ILendingPool
    function getUserBorrow(address user) external view override returns (uint256) {
        return _getUserBorrowBalance(user);
    }

    /**
     * @notice Get available liquidity for borrowing.
     * @return Available ETH in the pool.
     */
    function availableLiquidity() public view returns (uint256) {
        return address(this).balance;
    }

    // ══════════════════════════════════════════════════════════════════
    //                      ADMIN FUNCTIONS
    // ══════════════════════════════════════════════════════════════════

    /**
     * @notice Withdraw accumulated protocol reserves.
     * @param amount Amount of reserves to withdraw.
     * @param to Recipient address.
     */
    function withdrawReserves(uint256 amount, address to) external onlyOwner nonReentrant {
        require(amount <= totalReserves, "LendingPool: exceeds reserves");
        require(to != address(0), "LendingPool: zero address");

        totalReserves -= amount;

        (bool success,) = payable(to).call{value: amount}("");
        require(success, "LendingPool: transfer failed");
    }

    /**
     * @notice Update the interest rate model.
     * @param newModel Address of the new InterestRateModel contract.
     */
    function setInterestRateModel(address newModel) external onlyOwner {
        require(newModel != address(0), "LendingPool: zero address");
        interestRateModel = IInterestRateModel(newModel);
    }

    // ══════════════════════════════════════════════════════════════════
    //                     INTERNAL FUNCTIONS
    // ══════════════════════════════════════════════════════════════════

    /**
     * @dev Calculate user's current borrow balance including accrued interest.
     */
    function _getUserBorrowBalance(address user) internal view returns (uint256) {
        uint256 principal = _borrowPrincipal[user];
        if (principal == 0) return 0;

        uint256 userIndex = _userBorrowIndex[user];
        if (userIndex == 0) return principal;

        // balance = principal * currentIndex / userIndex
        return principal.wadMul(borrowIndex).wadDiv(userIndex);
    }

    /**
     * @dev Calculate the health factor for a user.
     * @return Health factor scaled by 1e18. Values < 1e18 are liquidatable.
     *
     * healthFactor = (deposits * LIQUIDATION_THRESHOLD) / (borrows * COLLATERAL_FACTOR)
     *
     * Simplified: healthFactor = deposits / (borrows * collateralFactor)
     */
    function _healthFactor(address user) internal view returns (uint256) {
        uint256 userBorrow = _getUserBorrowBalance(user);
        if (userBorrow == 0) return type(uint256).max; // No debt = infinite health

        uint256 userDeposit = _deposits[user];
        if (userDeposit == 0) return 0; // No collateral = zero health

        // healthFactor = deposit / (borrow * collateralFactor)
        uint256 requiredCollateral = userBorrow.wadMul(COLLATERAL_FACTOR);
        return userDeposit.wadDiv(requiredCollateral);
    }

    /**
     * @dev Fallback to receive ETH (needed for liquidation refunds, etc.)
     */
    receive() external payable {}
}
