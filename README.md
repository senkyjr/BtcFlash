# BtcFlash

A specialized AMM liquidity pool designed to facilitate trustless, zero-collateral sBTC flash loans on the Stacks blockchain. BtcFlash utilizes Clarity smart contracts to ensure atomic execution and settlement, enabling developers to borrow large amounts of sBTC without collateral within a single transaction.

## Overview

BtcFlash is a flash loan protocol built on Stacks that allows users to borrow sBTC (synthetic Bitcoin) instantly without collateral, provided the loan is repaid within the same transaction. The protocol features an automated market maker (AMM) design with a liquidity pool, fee collection mechanism, and comprehensive security measures including reentrancy protection and emergency pause functionality.

## Features

- **Zero-Collateral Flash Loans**: Borrow any amount of sBTC up to the pool's total liquidity without providing collateral
- **Atomic Execution**: All operations are guaranteed to execute atomically or revert completely
- **Liquidity Pool Management**: Providers can add and remove liquidity to earn fees from flash loans
- **Low Fee Structure**: 0.09% (9 basis points) fee on all flash loans
- **Reentrancy Protection**: Built-in guards prevent reentrancy attacks during flash loan execution
- **Emergency Controls**: Owner-controlled pause mechanism for emergency situations
- **Borrower Authorization System**: Optional authorization system for controlling flash loan access
- **Comprehensive Tracking**: Complete records of all flash loans and liquidity provider activities
- **Share-Based Liquidity**: Fair distribution of fees to liquidity providers through a share-based system

## Technical Specifications

### Blockchain Platform
- **Blockchain**: Stacks
- **Language**: Clarity (Version 3)
- **Epoch**: Latest

### Key Parameters
- **Flash Loan Fee**: 0.09% (9/10000)
- **Minimum Loan Amount**: 1,000 units (to prevent division by zero)
- **Token**: sBTC (SIP-010 fungible token)

### Security Features
- Reentrancy guards on critical functions
- Owner-only administrative functions
- Paused state for emergency stops
- Flash loan validation and repayment verification
- Atomic transaction execution guarantees

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed on your system
- Node.js (for development tooling)
- A Stacks wallet for deployment

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd BtcFlash
```

2. Navigate to the contract directory:
```bash
cd BtcFlash_contract
```

3. Install dependencies:
```bash
npm install
```

4. Check the contract:
```bash
clarinet check
```

5. Run tests (if available):
```bash
clarinet test
```

## Usage Examples

### Adding Liquidity

Liquidity providers can add sBTC to the pool and receive shares representing their portion of the pool:

```clarity
;; Add 100,000 sBTC to the pool
(contract-call? .BtcFlash add-liquidity u100000)
;; Returns: (ok shares-minted)
```

### Removing Liquidity

Providers can withdraw their liquidity by burning their shares:

```clarity
;; Remove liquidity by burning 50,000 shares
(contract-call? .BtcFlash remove-liquidity u50000)
;; Returns: (ok amount-withdrawn)
```

### Executing a Flash Loan

To execute a flash loan, your contract must implement the `flash-loan-callback` trait:

```clarity
;; Define your borrower contract
(define-public (execute-flash-loan (amount uint) (source principal))
    (begin
        ;; Your arbitrage logic here
        ;; ...

        ;; Repay the loan + fee
        (contract-call? .BtcFlash repay-flash-loan repayment-amount)
        (ok true)
    )
)

;; Execute flash loan
(contract-call? .BtcFlash flash-loan u1000000 .your-borrower-contract)
```

### Querying Pool Information

```clarity
;; Get current pool state
(contract-call? .BtcFlash get-pool-info)
;; Returns: {total-liquidity, total-fees-collected, is-paused, flash-loan-in-progress, loan-counter}

;; Check if a flash loan is possible
(contract-call? .BtcFlash can-flash-loan u500000)
;; Returns: (ok true) or (ok false)

;; Calculate fee for a loan amount
(contract-call? .BtcFlash calculate-flash-loan-fee u1000000)
;; Returns: fee amount (900 for 1,000,000)

;; Get provider information
(contract-call? .BtcFlash get-provider-info 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
;; Returns: (optional {amount, shares, last-deposit-block})
```

## Contract Functions

### Public Functions

#### Liquidity Management

**`add-liquidity (amount uint)`**
- Adds liquidity to the pool
- Parameters: `amount` - Amount of sBTC to deposit
- Returns: Number of shares minted
- Errors: `err-invalid-amount`, `err-pool-paused`

**`remove-liquidity (shares uint)`**
- Removes liquidity from the pool
- Parameters: `shares` - Number of shares to burn
- Returns: Amount of sBTC withdrawn
- Errors: `err-invalid-amount`, `err-insufficient-liquidity`, `err-pool-paused`, `err-reentrancy`

#### Flash Loan Operations

**`flash-loan (amount uint) (borrower <flash-loan-callback>)`**
- Executes a flash loan
- Parameters:
  - `amount` - Amount of sBTC to borrow
  - `borrower` - Contract implementing flash-loan-callback trait
- Returns: `{loan-id, amount, fee}`
- Errors: `err-invalid-amount`, `err-insufficient-liquidity`, `err-pool-paused`, `err-reentrancy`, `err-flash-loan-not-repaid`

**`repay-flash-loan (amount uint)`**
- Repays a flash loan (called by borrower contract)
- Parameters: `amount` - Amount to repay (principal + fee)
- Returns: `true` on success
- Errors: `err-unauthorized`

#### Administrative Functions (Owner Only)

**`authorize-borrower (borrower principal)`**
- Authorizes a borrower for flash loans
- Parameters: `borrower` - Principal to authorize
- Returns: `true` on success
- Errors: `err-owner-only`

**`revoke-borrower (borrower principal)`**
- Revokes borrower authorization
- Parameters: `borrower` - Principal to revoke
- Returns: `true` on success
- Errors: `err-owner-only`

**`pause-pool ()`**
- Pauses all pool operations (emergency use)
- Returns: `true` on success
- Errors: `err-owner-only`, `err-pool-paused`

**`unpause-pool ()`**
- Resumes pool operations
- Returns: `true` on success
- Errors: `err-owner-only`, `err-pool-paused`

### Read-Only Functions

**`get-pool-info ()`**
- Returns current pool state including liquidity, fees, and status

**`get-provider-info (provider principal)`**
- Returns liquidity provider's position details

**`get-flash-loan-record (loan-id uint)`**
- Returns details of a specific flash loan

**`is-authorized-borrower (borrower principal)`**
- Checks if a borrower is authorized

**`calculate-flash-loan-fee (amount uint)`**
- Calculates the fee for a given loan amount

**`get-repayment-amount (amount uint)`**
- Calculates total repayment amount (principal + fee)

**`get-provider-share-value (provider principal)`**
- Returns the current value of a provider's shares

**`can-flash-loan (amount uint)`**
- Checks if a flash loan of the specified amount is possible

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | `err-owner-only` | Action restricted to contract owner |
| u101 | `err-insufficient-liquidity` | Pool lacks sufficient liquidity |
| u102 | `err-invalid-amount` | Invalid amount parameter |
| u103 | `err-flash-loan-not-repaid` | Flash loan was not repaid properly |
| u104 | `err-unauthorized` | Unauthorized access attempt |
| u105 | `err-pool-paused` | Pool is currently paused |
| u106 | `err-invalid-fee` | Invalid fee parameter |
| u107 | `err-slippage-exceeded` | Slippage tolerance exceeded |
| u108 | `err-reentrancy` | Reentrancy attempt detected |

## Deployment Guide

### Local Deployment (Devnet)

1. Configure your devnet settings in `settings/Devnet.toml`

2. Deploy using Clarinet:
```bash
clarinet integrate
```

3. Deploy the contract:
```bash
clarinet deployments apply -p deployments/default.devnet-plan.yaml
```

### Testnet Deployment

1. Configure your testnet settings in `settings/Testnet.toml`

2. Ensure you have STX for deployment fees

3. Deploy to testnet:
```bash
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Audit the contract thoroughly before deployment

3. Deploy to mainnet:
```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

4. Verify the deployed contract on [Stacks Explorer](https://explorer.stacks.co/)

## Security Considerations

### Flash Loan Security

- **Atomic Execution**: All flash loans must be repaid within the same transaction or the entire transaction reverts
- **Reentrancy Protection**: The contract uses a `flash-loan-in-progress` flag to prevent reentrancy attacks
- **Repayment Verification**: The contract verifies that the pool balance increased by at least the loan amount plus fee

### Liquidity Provider Protection

- **Share-Based System**: Fair distribution ensures providers receive proportional fees
- **Withdrawal Protection**: Cannot withdraw during an active flash loan
- **Emergency Pause**: Owner can pause the pool in case of discovered vulnerabilities

### Best Practices for Borrowers

1. **Implement the Callback Trait**: Your contract must implement `flash-loan-callback` correctly
2. **Ensure Repayment**: Always calculate and repay the exact amount (principal + fee)
3. **Handle Failures**: Implement proper error handling in your callback
4. **Test Thoroughly**: Test your flash loan logic extensively on testnet
5. **Gas Considerations**: Ensure your callback has sufficient gas for execution

### Known Limitations

- The contract assumes sBTC is a SIP-010 fungible token (integration required)
- Share calculation uses simple proportional logic (first depositor gets 1:1 shares)
- No time-weighted average price (TWAP) oracle integration
- No maximum flash loan limit (limited only by pool liquidity)

## Integration Requirements

To fully integrate BtcFlash with sBTC, you will need to:

1. Import the sBTC SIP-010 token contract
2. Add token transfer calls in `add-liquidity` and `remove-liquidity`
3. Add token transfer calls in `flash-loan` and `repay-flash-loan`
4. Test the complete flow with actual sBTC tokens

Example token integration:
```clarity
;; In add-liquidity
(try! (contract-call? .sbtc-token transfer amount tx-sender (as-contract tx-sender) none))

;; In remove-liquidity
(try! (as-contract (contract-call? .sbtc-token transfer amount-to-withdraw tx-sender sender none)))
```

## Use Cases

### Arbitrage
Execute risk-free arbitrage between different decentralized exchanges without requiring upfront capital.

### Collateral Swapping
Swap collateral in lending protocols without needing to close positions.

### Liquidation
Liquidate under-collateralized positions and repay the loan in a single transaction.

### Self-Liquidation
Close your own position by borrowing funds to repay debt and unlock collateral.

## Development

### Project Structure
```
BtcFlash/
├── BtcFlash_contract/
│   ├── contracts/
│   │   └── BtcFlash.clar       # Main contract
│   ├── settings/
│   │   ├── Devnet.toml         # Devnet configuration
│   │   ├── Testnet.toml        # Testnet configuration
│   │   └── Mainnet.toml        # Mainnet configuration
│   ├── Clarinet.toml           # Project configuration
│   └── package.json            # Node dependencies
└── README.md                    # This file
```

### Testing

Create test files in the `tests/` directory:

```typescript
// Example test structure
import { Clarinet, Tx, Chain, Account } from '@stacks/clarinet';

Clarinet.test({
    name: "Test flash loan execution",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        // Test implementation
    }
});
```

## Contributing

Contributions are welcome! Please ensure:

1. All tests pass
2. Code follows Clarity best practices
3. Security considerations are documented
4. Changes are backwards compatible (or breaking changes are clearly noted)

## License

Please refer to the LICENSE file in the repository for licensing information.

## Audits

This contract has not been audited. Use at your own risk. A professional security audit is strongly recommended before mainnet deployment.

## Support

For questions, issues, or contributions:
- Open an issue in the repository
- Review existing documentation
- Check Stacks and Clarity resources

## Acknowledgments

Built on the Stacks blockchain using Clarity smart contracts. Inspired by flash loan implementations on Ethereum and other DeFi platforms.

## Disclaimer

This software is provided "as is" without warranty of any kind. Flash loans are complex financial instruments that can result in loss of funds if used improperly. Users should thoroughly understand the risks before interacting with this protocol.
