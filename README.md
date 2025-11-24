# KeyFlow

A cross-chain AMM pool utilizing multi-signature BTC custody, ensuring high security and decentralized asset control on the Stacks blockchain.

## Overview

KeyFlow is a decentralized Automated Market Maker (AMM) protocol that enables trustless swaps between STX and BTC. The protocol utilizes a multi-signature authorization system for secure cross-chain asset management and liquidity provision, combining the security of Bitcoin with the programmability of Stacks smart contracts.

## Features

### Core AMM Functionality
- **Constant Product Market Maker**: Implements the x * y = k formula for fair and predictable pricing
- **Liquidity Provision**: Users can add and remove liquidity to earn trading fees
- **LP Token Minting**: Fungible LP tokens (keyflow-lp) represent liquidity provider shares
- **Swap Quotes**: Read-only functions to preview swap outcomes before execution

### Multi-Signature Security
- **Configurable Threshold**: Adjustable M-of-N multi-signature requirements (default 2-of-N)
- **Custody Proposals**: Formal proposal system for BTC operations with expiry protection
- **Signature Tracking**: Transparent tracking of signer approvals per proposal
- **Signer Management**: Owner-controlled addition and removal of authorized signers

### Cross-Chain Integration
- **BTC Custody Management**: Secure handling of Bitcoin assets through multi-sig coordination
- **STX/BTC Pools**: Native support for Stacks-to-Bitcoin liquidity pairs
- **Off-Chain Coordination**: Custody operations executed by authorized signers after on-chain approval

### Protocol Safety
- **Emergency Pause**: Owner can pause all protocol operations
- **Slippage Protection**: Minimum output checks prevent unfavorable trades
- **Fee Accumulation**: Transparent fee tracking for both STX and BTC
- **Proposal Expiry**: 144-block (~24 hour) expiration on custody proposals

## Technical Specifications

| Parameter | Value |
|-----------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Swap Fee | 0.30% (30 basis points) |
| Proposal Expiry | 144 blocks (~24 hours) |
| Default Signatures Required | 2-of-N |
| LP Token Standard | Fungible Token (SIP-010 compatible) |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Caller is not contract owner |
| u101 | err-not-authorized | Caller lacks required authorization |
| u102 | err-invalid-amount | Amount must be greater than zero |
| u103 | err-insufficient-balance | User has insufficient balance |
| u104 | err-pool-empty | Pool has no liquidity |
| u105 | err-slippage-too-high | Output below minimum acceptable |
| u106 | err-already-signer | Address is already a signer |
| u107 | err-not-signer | Address is not a signer |
| u108 | err-insufficient-signatures | Not enough signatures for execution |
| u109 | err-proposal-expired | Proposal has exceeded expiry blocks |
| u110 | err-already-signed | Signer has already signed proposal |
| u111 | err-proposal-not-found | Proposal ID does not exist |
| u112 | err-proposal-already-executed | Proposal has already been executed |
| u113 | err-invalid-signer-count | Invalid signer count configuration |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v1.0.0 or higher)
- [Node.js](https://nodejs.org/) (v16 or higher)
- npm or yarn

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/KeyFlow.git
cd KeyFlow
```

2. Install dependencies:
```bash
cd KeyFlow_contract
npm install
```

3. Run tests:
```bash
clarinet test
```

4. Start local development console:
```bash
clarinet console
```

## Usage Examples

### Initialize Signers

Set up the initial multi-sig configuration (owner only):

```clarity
;; Initialize with 3 signers requiring 2 signatures
(contract-call? .KeyFlow initialize-signers
  (list 'ST1SIGNER1... 'ST2SIGNER2... 'ST3SIGNER3...)
  u2)
```

### Add Liquidity

Provide liquidity to the STX/BTC pool:

```clarity
;; Add 1000 STX and 10000 satoshis
(contract-call? .KeyFlow add-liquidity u1000000000 u10000)
```

### Remove Liquidity

Withdraw your liquidity position:

```clarity
;; Remove 500 LP tokens
(contract-call? .KeyFlow remove-liquidity u500)
```

### Swap STX for BTC

Execute a swap with slippage protection:

```clarity
;; Swap 100 STX for minimum 900 satoshis
(contract-call? .KeyFlow swap-stx-for-btc u100000000 u900)
```

### Get Swap Quote

Preview swap outcomes before executing:

```clarity
;; Get quote for swapping 100 STX
(contract-call? .KeyFlow get-stx-to-btc-quote u100000000)
;; Returns: { btc-out: u..., fee: u... }

;; Get quote for swapping 1000 satoshis
(contract-call? .KeyFlow get-btc-to-stx-quote u1000)
;; Returns: { stx-out: u..., fee: u... }
```

### Create and Execute Custody Proposal

Signers coordinate BTC operations through proposals:

```clarity
;; Create a withdrawal proposal (signer only)
(contract-call? .KeyFlow create-custody-proposal
  "withdraw"
  u50000
  0x[btc-recipient-address])

;; Sign the proposal (other signers)
(contract-call? .KeyFlow sign-proposal u0)

;; Execute after sufficient signatures
(contract-call? .KeyFlow execute-proposal u0)
```

### Query Pool State

```clarity
;; Get current pool reserves
(contract-call? .KeyFlow get-pool-reserves)
;; Returns: { stx-balance: u..., btc-balance: u..., total-lp-supply: u... }

;; Check user LP balance
(contract-call? .KeyFlow get-lp-balance 'ST1USER...)

;; Get protocol status
(contract-call? .KeyFlow get-protocol-status)
```

## Contract Functions Documentation

### Public Functions

#### Signer Management

| Function | Parameters | Access | Description |
|----------|------------|--------|-------------|
| `initialize-signers` | `(initial-signers (list 5 principal)) (required uint)` | Owner | Initialize multi-sig with up to 5 signers |
| `add-signer` | `(new-signer principal)` | Owner | Add a new authorized signer |
| `remove-signer` | `(signer principal)` | Owner | Remove an existing signer |
| `set-required-signatures` | `(required uint)` | Owner | Update signature threshold |

#### Liquidity Operations

| Function | Parameters | Access | Description |
|----------|------------|--------|-------------|
| `add-liquidity` | `(stx-amount uint) (btc-amount uint)` | Public | Add liquidity and receive LP tokens |
| `remove-liquidity` | `(lp-amount uint)` | Public | Burn LP tokens to withdraw liquidity |

#### Swap Operations

| Function | Parameters | Access | Description |
|----------|------------|--------|-------------|
| `swap-stx-for-btc` | `(stx-amount uint) (min-btc-out uint)` | Public | Swap STX for BTC with slippage protection |
| `swap-btc-for-stx` | `(btc-amount uint) (min-stx-out uint) (recipient principal)` | Signer | Process BTC to STX swap after custody confirmation |

#### Custody Proposals

| Function | Parameters | Access | Description |
|----------|------------|--------|-------------|
| `create-custody-proposal` | `(action (string-ascii 20)) (amount uint) (recipient (buff 64))` | Signer | Create new BTC operation proposal |
| `sign-proposal` | `(proposal-id uint)` | Signer | Add signature to existing proposal |
| `execute-proposal` | `(proposal-id uint)` | Signer | Execute proposal after threshold met |

#### Protocol Control

| Function | Parameters | Access | Description |
|----------|------------|--------|-------------|
| `set-protocol-paused` | `(paused bool)` | Owner | Enable/disable emergency pause |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-pool-reserves` | None | Pool balances and LP supply |
| `get-stx-to-btc-quote` | `(stx-amount uint)` | Expected BTC output and fee |
| `get-btc-to-stx-quote` | `(btc-amount uint)` | Expected STX output and fee |
| `get-lp-balance` | `(user principal)` | User's LP token balance |
| `is-signer` | `(address principal)` | Boolean signer status |
| `get-proposal` | `(proposal-id uint)` | Proposal details or none |
| `get-multisig-config` | None | Required signatures and signer count |
| `get-accumulated-fees` | None | Total accumulated STX and BTC fees |
| `get-protocol-status` | None | Pause state and pool balances |
| `has-signed-proposal` | `(proposal-id uint) (signer principal)` | Boolean signature status |

## Deployment Guide

### Local Development

1. Start Clarinet console:
```bash
cd KeyFlow_contract
clarinet console
```

2. Deploy and test functions interactively in the REPL.

### Testnet Deployment

1. Configure your deployment in `settings/Testnet.toml`

2. Deploy to testnet:
```bash
clarinet deployment generate --testnet
clarinet deployment apply --testnet
```

3. Verify deployment on [Stacks Explorer](https://explorer.stacks.co/?chain=testnet)

### Mainnet Deployment

1. Configure production settings in `settings/Mainnet.toml`

2. Ensure all tests pass:
```bash
clarinet test
```

3. Deploy to mainnet:
```bash
clarinet deployment generate --mainnet
clarinet deployment apply --mainnet
```

4. Initialize signers immediately after deployment:
```clarity
(contract-call? .KeyFlow initialize-signers
  (list 'SP1SIGNER1... 'SP2SIGNER2... 'SP3SIGNER3...)
  u2)
```

### Post-Deployment Checklist

- [ ] Verify contract deployment on Stacks Explorer
- [ ] Initialize signers with trusted addresses
- [ ] Test add-liquidity with small amounts
- [ ] Verify multi-sig proposal flow works correctly
- [ ] Monitor initial swaps for expected behavior
- [ ] Set up monitoring for custody proposal events

## Security Considerations

### Access Control
- Contract owner has privileged access to signer management and protocol pause
- Multi-sig signers control BTC custody operations
- Regular users can only interact with liquidity and swap functions

### Multi-Signature Security
- All BTC custody operations require M-of-N signer approval
- Proposals expire after 144 blocks to prevent stale operations
- Signers cannot double-sign the same proposal
- Signer removal requires maintaining minimum threshold

### Economic Security
- Constant product formula prevents price manipulation within single trades
- Slippage protection safeguards users from sandwich attacks
- Fee accumulation is transparent and auditable
- LP token minting uses geometric mean for initial liquidity to prevent imbalanced attacks

### Operational Security
- Emergency pause can halt all protocol operations
- BTC balances tracked on-chain but held in off-chain multi-sig custody
- Proposal execution emits events for off-chain coordination

### Recommendations

1. **Signer Selection**: Choose signers with secure key management practices
2. **Signature Threshold**: Use at least 2-of-3 or 3-of-5 for production
3. **Monitoring**: Set up alerts for custody proposal creation and execution
4. **Key Rotation**: Plan for signer key rotation procedures
5. **Audit**: Conduct thorough security audit before mainnet deployment
6. **Insurance**: Consider coverage for smart contract risks

### Known Limitations

- BTC custody requires trust in the multi-sig signers
- Proposal expiry is fixed at 144 blocks
- Maximum of 5 initial signers during initialization
- Integer arithmetic may cause minor rounding in LP calculations

## Testing

Run the test suite:

```bash
cd KeyFlow_contract
clarinet test
```

Run tests with coverage:

```bash
clarinet test --coverage
```

## Project Structure

```
KeyFlow/
├── README.md
├── KeyFlow_contract/
│   ├── Clarinet.toml
│   ├── contracts/
│   │   └── KeyFlow.clar
│   ├── tests/
│   ├── settings/
│   ├── package.json
│   ├── tsconfig.json
│   └── vitest.config.js
└── .gitignore
```

## License

This project is licensed under the MIT License.

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## Support

For questions and support, please open an issue in the GitHub repository.
