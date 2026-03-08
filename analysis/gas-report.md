# ⛽ Gas Optimization Report

## DeFi Lending Security Audit — Gas Analysis

> Generated via `forge test --gas-report` and `forge snapshot`

---

## Summary

| Contract           | Function          | Min Gas | Avg Gas | Max Gas | # Calls |
|--------------------|-------------------|---------|---------|---------|---------|
| LendingPool        | deposit()         | —       | —       | —       | —       |
| LendingPool        | withdraw()        | —       | —       | —       | —       |
| LendingPool        | borrow()          | —       | —       | —       | —       |
| LendingPool        | repay()           | —       | —       | —       | —       |
| LendingPool        | liquidate()       | —       | —       | —       | —       |
| LendingPool        | accrueInterest()  | —       | —       | —       | —       |
| InterestRateModel  | getBorrowRate()   | —       | —       | —       | —       |
| InterestRateModel  | getSupplyRate()   | —       | —       | —       | —       |

> *To be populated after running `forge test --gas-report`*

---

## Optimization Opportunities

### 1. Storage Access Patterns
- [ ] Review SLOAD/SSTORE operations in hot paths
- [ ] Consider packing related storage variables
- [ ] Evaluate caching storage reads in local variables

### 2. Computation Efficiency
- [ ] Review WadRayMath operations for unnecessary intermediate calculations
- [ ] Check if any view functions can be optimized
- [ ] Evaluate unchecked blocks for safe arithmetic

### 3. Calldata vs Memory
- [ ] Audit function parameters for calldata usage where applicable

### 4. Event Emission
- [ ] Verify indexed parameters are meaningful for filtering
- [ ] Avoid emitting redundant data

---

## Recommendations

| ID | Category | Description | Estimated Savings |
|----|----------|-------------|-------------------|
| G-01 | — | — | — |
| G-02 | — | — | — |

> *To be populated during the audit.*
