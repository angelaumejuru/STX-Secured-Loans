# STX Collateralized Lending Protocol

A decentralized peer-to-peer lending platform built on the Stacks blockchain that enables users to borrow stablecoins by depositing STX tokens as collateral.

## Overview

This protocol provides a trustless lending system where borrowers can access liquidity without selling their STX holdings. The system maintains stability through over-collateralization requirements, real-time price tracking via oracle feeds, and automated liquidation mechanisms for under-collateralized positions.

## Key Features

### Core Functionality
- **Collateral Deposits**: Users deposit STX tokens to secure their borrowing capacity
- **Borrowing**: Access stablecoin loans backed by deposited collateral
- **Repayment**: Pay back loans with automatic protocol fee deduction
- **Collateral Withdrawal**: Retrieve collateral while maintaining minimum collateralization ratios
- **Liquidation System**: Automated liquidation of under-collateralized positions

### Safety Mechanisms
- Over-collateralization requirement of 150%
- Liquidation threshold at 130% collateralization ratio
- Oracle-based price feeds for accurate asset valuation
- Position health monitoring and risk metrics

### Governance
- Administrative controls for protocol parameters
- Fee rate adjustments (maximum 10%)
- Oracle price feed updates
- Administrative privilege transfers

## Protocol Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| Minimum Collateral Ratio | 150% | Required collateralization to maintain position |
| Liquidation Threshold | 130% | Ratio below which positions become liquidatable |
| Maximum Fee Percentage | 10% | Upper limit for protocol fees |
| Initial Protocol Fee | 1% | Default fee rate on repayments |

## Smart Contract Functions

### Public Functions

#### Account Management
- `initialize-borrower-account`: Create a new lending position
- `deposit-collateral`: Add STX tokens as collateral
- `withdraw-collateral`: Remove collateral while maintaining minimum ratios

#### Borrowing Operations
- `execute-borrow-transaction`: Take out a loan against deposited collateral
- `execute-repayment-transaction`: Repay outstanding debt with automatic fee deduction

#### Liquidation
- `execute-position-liquidation`: Liquidate under-collateralized positions

#### Administrative Functions
- `update-asset-price-feed`: Update oracle price for assets
- `modify-protocol-fee-rate`: Adjust the protocol fee percentage
- `transfer-administrative-control`: Transfer admin privileges

### Read-Only Functions

#### Position Information
- `fetch-borrower-position`: Get complete position details for an address
- `compute-position-collateral-ratio`: Calculate current collateralization percentage
- `compute-maximum-borrowing-capacity`: Determine maximum borrowable amount
- `check-position-liquidation-eligibility`: Check if position can be liquidated
- `compute-position-health-factor`: Calculate distance from liquidation
- `fetch-comprehensive-position-details`: Get all position metrics and risk indicators

#### Protocol Statistics
- `fetch-protocol-statistics`: Get system-wide metrics and parameters
- `compute-protocol-utilization-rate`: Calculate percentage of collateral borrowed against
- `fetch-stx-market-price`: Get current STX price from oracle

## Usage Examples

### Creating an Account and Depositing Collateral

```clarity
;; Step 1: Initialize account
(contract-call? .lending-protocol initialize-borrower-account)

;; Step 2: Deposit 1000 STX as collateral
(contract-call? .lending-protocol deposit-collateral u1000)
```

### Borrowing Against Collateral

```clarity
;; Borrow 500 stablecoins (assuming STX price allows for this amount)
(contract-call? .lending-protocol execute-borrow-transaction u500)
```

### Repaying Debt

```clarity
;; Repay 200 stablecoins (1% fee will be deducted automatically)
(contract-call? .lending-protocol execute-repayment-transaction u200)
```

### Withdrawing Collateral

```clarity
;; Withdraw 100 STX (must maintain 150% collateralization)
(contract-call? .lending-protocol withdraw-collateral u100)
```

### Checking Position Health

```clarity
;; View comprehensive position details
(contract-call? .lending-protocol fetch-comprehensive-position-details tx-sender)

;; Check if position is at risk
(contract-call? .lending-protocol check-position-liquidation-eligibility tx-sender)
```

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u1 | ERR-UNAUTHORIZED-ACCESS | Caller lacks required permissions |
| u2 | ERR-INSUFFICIENT-COLLATERAL-BALANCE | Withdrawal exceeds available collateral |
| u3 | ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY | Protocol lacks funds for loan |
| u4 | ERR-INADEQUATE-COLLATERAL-RATIO | Action would violate collateralization requirements |
| u5 | ERR-BORROWER-ACCOUNT-NOT-FOUND | Account must be initialized first |
| u6 | ERR-BORROWER-ACCOUNT-ALREADY-EXISTS | Account already exists |
| u7 | ERR-INVALID-TRANSACTION-AMOUNT | Amount is invalid or causes overflow |
| u8 | ERR-LIQUIDATION-CONDITIONS-NOT-MET | Position not eligible for liquidation |
| u9 | ERR-PROTOCOL-FEE-EXCEEDS-MAXIMUM | Fee rate exceeds 10% limit |
| u10 | ERR-ZERO-AMOUNT-NOT-ALLOWED | Amount must be greater than zero |

## Risk Considerations

### For Borrowers
- Market volatility can trigger liquidation if STX price drops
- Maintain collateralization above 150% to avoid liquidation risk
- Monitor health factor regularly, especially during market volatility
- Protocol fees apply to all repayments

### For Liquidators
- Liquidation is profitable when collateral value exceeds debt
- Must have sufficient funds to cover the debt being liquidated
- Competition from other liquidators may affect profitability

### Protocol Risks
- Oracle dependency for accurate price feeds
- Smart contract risk inherent to blockchain applications
- Administrative controls require trust in protocol governance

## Security Features

- Over-collateralization prevents most default scenarios
- Liquidation mechanism protects protocol solvency
- Position validation on every transaction
- Overflow protection on all arithmetic operations
- Access control for administrative functions

## Protocol Statistics

The protocol tracks system-wide metrics including:
- Total collateral locked
- Total outstanding debt
- Number of active borrowers
- Current fee rate
- Utilization rate
- Current STX price

Access these metrics via the `fetch-protocol-statistics` function.