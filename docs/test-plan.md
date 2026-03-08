# 🧪 Test Plan — DeFi Lending Security Audit

## 1. Scope

All smart contracts under `src/`:
- `LendingPool.sol` — Core lending logic
- `InterestRateModel.sol` — Rate curve calculations
- `libraries/WadRayMath.sol` — Fixed-point arithmetic
- `interfaces/` — Contract interfaces

---

## 2. Test Categories

### 2.1 Unit Tests
| Test File | Coverage Target | Status |
|-----------|----------------|--------|
| `test/LendingPool.t.sol` | >95% | ⬜ |
| `test/InterestRateModel.t.sol` | >95% | ⬜ |

### 2.2 Attack Simulations
| Test File | Attack Vector | Status |
|-----------|--------------|--------|
| `test/attacks/Reentrancy.t.sol` | Reentrancy via ETH callbacks | ⬜ |
| `test/attacks/FlashLoanExploit.t.sol` | Flash loan collateral bypass | ⬜ |

### 2.3 Invariant / Fuzz Testing
| Test File | Invariant | Status |
|-----------|-----------|--------|
| `test/invariants/LendingPoolInvariant.t.sol` | Solvency, index monotonicity | ⬜ |

---

## 3. Test Matrix

### LendingPool.sol

| Function | Happy Path | Revert Cases | Edge Cases | Fuzz |
|----------|-----------|--------------|------------|------|
| `deposit()` | ✅ | ✅ below min | ✅ dust amounts | ✅ |
| `withdraw()` | ✅ | ✅ zero, insufficient | ✅ full withdrawal | ✅ |
| `borrow()` | ✅ | ✅ zero, insufficient collateral/liquidity | ✅ max borrow | — |
| `repay()` | ✅ | ✅ zero, no borrow | ✅ excess refund | — |
| `liquidate()` | — | ✅ healthy, self-liq, zero | — | — |
| `accrueInterest()` | ✅ | — | ✅ same block, long period | — |
| Admin functions | ✅ | ✅ non-owner, zero addr | — | — |

### InterestRateModel.sol

| Function | Happy Path | Edge Cases | Fuzz |
|----------|-----------|------------|------|
| `utilizationRate()` | ✅ | ✅ zero deposits/borrows | ✅ bounded |
| `getBorrowRate()` | ✅ below/at/above kink | ✅ dust, large amounts | ✅ monotonic |
| `getSupplyRate()` | ✅ | ✅ zero util | ✅ never > borrow |

---

## 4. Static Analysis Checklist

- [ ] Run Slither with `analysis/slither.config.json`
- [ ] Review all High/Medium findings
- [ ] Document false positives
- [ ] Run `forge inspect LendingPool storage-layout`

---

## 5. Gas Analysis Checklist

- [ ] Run `forge test --gas-report`
- [ ] Run `forge snapshot`
- [ ] Identify top 3 most expensive functions
- [ ] Document optimization opportunities in `analysis/gas-report.md`

---

## 6. Commands

```bash
# Full test suite
forge test -vvv

# Coverage report
forge coverage

# Gas report
forge test --gas-report

# Specific attack tests
forge test --match-path test/attacks/ -vvvv

# Fuzz with more runs
forge test --fuzz-runs 10000

# Invariant tests
forge test --match-path test/invariants/ -vvvv
```
