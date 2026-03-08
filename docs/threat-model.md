# 🎯 Threat Model — DeFi Lending Protocol

## 1. System Overview

The DeFi Lending Protocol allows users to:
- **Deposit** ETH as collateral
- **Borrow** ETH against their collateral (overcollateralized)
- **Repay** loans with accrued interest
- **Liquidate** undercollateralized positions for a bonus

---

## 2. Assets at Risk

| Asset | Description | Impact if Compromised |
|-------|-------------|----------------------|
| User Deposits | ETH collateral locked in pool | Direct financial loss |
| Borrow Positions | Outstanding loan tracking | Incorrect debt accounting |
| Interest Accrual | Compound interest on borrows | Revenue loss or user overcharge |
| Protocol Reserves | Treasury from interest spread | Protocol insolvency |

---

## 3. Threat Actors

| Actor | Motivation | Capability |
|-------|-----------|------------|
| External Attacker | Financial gain | Deploy malicious contracts, flash loans |
| Malicious Borrower | Avoid repayment | Manipulate health factor, exploit liquidation |
| MEV Bot | Extract value | Sandwich attacks, front-running liquidations |
| Compromised Owner | Rug pull | Admin key access, model manipulation |

---

## 4. Attack Vectors

### 4.1 🔴 Critical — Reentrancy
- **Target**: `withdraw()`, `borrow()`, `liquidate()`
- **Mechanism**: Re-enter via ETH transfer callback before state update
- **Mitigation**: `nonReentrant` modifier, CEI pattern
- **Test**: `test/attacks/Reentrancy.t.sol`

### 4.2 🔴 Critical — Flash Loan Exploitation
- **Target**: `deposit()` → `borrow()` → `withdraw()` in single tx
- **Mechanism**: Temporary collateral to extract unbacked loans
- **Mitigation**: Collateral factor check post-borrow, withdrawal health check
- **Test**: `test/attacks/FlashLoanExploit.t.sol`

### 4.3 🟠 High — Interest Rate Manipulation
- **Target**: `InterestRateModel.getBorrowRate()`
- **Mechanism**: Large deposit/withdraw to shift utilization curve
- **Mitigation**: Rate curve design with steep slope above kink
- **Test**: `test/InterestRateModel.t.sol`

### 4.4 🟠 High — Liquidation Front-Running
- **Target**: `liquidate()`
- **Mechanism**: MEV bot front-runs liquidation for bonus
- **Mitigation**: Partial liquidation cap (50%), fair ordering

### 4.5 🟡 Medium — Precision Loss in Interest
- **Target**: `accrueInterest()`
- **Mechanism**: Rounding errors compound over time
- **Mitigation**: WadRayMath with half-up rounding
- **Test**: Fuzz tests for monotonicity and bounds

### 4.6 🟡 Medium — Owner Centralization
- **Target**: `setInterestRateModel()`, `withdrawReserves()`
- **Mechanism**: Owner sets malicious rate model or drains reserves
- **Mitigation**: Timelock, multi-sig (recommended for production)

---

## 5. Trust Assumptions

1. Owner is trusted to not set malicious interest rate model
2. Block timestamps are approximately correct (no miner manipulation)
3. Solidity 0.8.20 arithmetic overflow protection holds
4. ETH transfers via `call` are reliable

---

## 6. Invariants to Verify

- [ ] Pool ETH balance >= totalDeposits - totalBorrows
- [ ] Borrow index only increases
- [ ] No user can borrow without sufficient collateral
- [ ] Liquidation only occurs below health factor threshold
- [ ] Protocol reserves never go negative
