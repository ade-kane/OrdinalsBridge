# OrdinalsBridge

A decentralized cross-chain AMM (Automated Market Maker) liquidity pool for Bitcoin Ordinals and Stacks NFT tokens. OrdinalsBridge enables seamless trading, liquidity provision, and cross-chain bridging between Bitcoin Ordinals and Stacks-based NFTs.

## Features

### Core Trading Features
- **NFT Marketplace**: Create, manage, and trade NFT listings with escrow functionality
- **Cross-Chain Support**: Bridge Bitcoin Ordinals and Stacks NFTs
- **Automated Market Maker**: Constant product formula (x*y=k) for token swaps
- **Liquidity Pools**: Create and manage liquidity pools for NFT-token pairs
- **LP Token System**: Mint and burn liquidity provider tokens for pool participation

### Protocol Features
- **Protocol Fees**: Configurable fee structure (default 0.25%)
- **Slippage Protection**: Minimum output amount validation for swaps
- **Ownership Verification**: SIP-009 compliant NFT ownership checks
- **Volume Tracking**: Protocol-wide trading volume metrics
- **Escrow System**: Secure NFT custody during trading

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity v2.5
- **Token Standard**: SIP-009 (NFTs), Custom Fungible Token (LP tokens)
- **Contract Version**: 1.0.0
- **Epoch**: 2.5

### Smart Contract Architecture

The contract implements several key components:

1. **NFT Trading Engine**: Manages listings, purchases, and cancellations
2. **AMM Liquidity System**: Handles pool creation and liquidity management
3. **Cross-Chain Bridge**: Manages bridge requests between chains
4. **Fee Management**: Protocol fee collection and distribution

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) (v18 or higher)
- [Clarinet](https://github.com/hirosystems/clarinet) CLI tool
- [Git](https://git-scm.com/)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd OrdinalsBridge
```

2. Navigate to the contract directory:
```bash
cd OrdinalsBridge_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify installation:
```bash
clarinet check
```

## Usage Examples

### Creating an NFT Listing

```clarity
;; List an NFT for cross-chain trading
(contract-call? .OrdinalsBridge create-nft-listing
  .my-nft-contract
  u1 ;; token-id
  u1000000 ;; price in microSTX
  "stacks" ;; chain-type
  none ;; ordinal-id (for Bitcoin ordinals)
)
```

### Purchasing an NFT

```clarity
;; Purchase an NFT from a listing
(contract-call? .OrdinalsBridge purchase-nft
  u1 ;; listing-id
  .my-nft-contract
)
```

### Creating a Liquidity Pool

```clarity
;; Create a new liquidity pool
(contract-call? .OrdinalsBridge create-liquidity-pool
  'SP1234...TOKEN-A ;; token-a-contract
  u1000000 ;; token-a-amount
  'SP5678...TOKEN-B ;; token-b-contract
  u2000000 ;; token-b-amount
)
```

### Adding Liquidity

```clarity
;; Add liquidity to an existing pool
(contract-call? .OrdinalsBridge add-liquidity
  u1 ;; pool-id
  u500000 ;; token-a-amount
  u1100000 ;; max-token-b-amount (slippage protection)
)
```

### Token Swapping

```clarity
;; Swap tokens in a liquidity pool
(contract-call? .OrdinalsBridge swap-tokens
  u1 ;; pool-id
  u100000 ;; token-in-amount
  u90000 ;; min-token-out-amount (slippage protection)
  true ;; token-a-to-b direction
)
```

## Contract Functions Documentation

### Public Functions

#### NFT Trading Functions

- **`create-nft-listing`**: Creates a new NFT listing for cross-chain trading
  - Parameters: nft-contract, token-id, price, chain-type, ordinal-id
  - Returns: listing-id
  - Requires: NFT ownership verification

- **`purchase-nft`**: Purchases an NFT from an active listing
  - Parameters: listing-id, nft-contract
  - Returns: boolean success
  - Includes: Protocol fee deduction and escrow release

- **`cancel-nft-listing`**: Cancels an active NFT listing
  - Parameters: listing-id, nft-contract
  - Returns: boolean success
  - Requires: Original seller authorization

#### Liquidity Pool Functions

- **`create-liquidity-pool`**: Creates a new AMM liquidity pool
  - Parameters: token-a-contract, token-a-amount, token-b-contract, token-b-amount
  - Returns: pool-id
  - Mints: Initial LP tokens based on geometric mean

- **`add-liquidity`**: Adds liquidity to an existing pool
  - Parameters: pool-id, token-a-amount, max-token-b-amount
  - Returns: token-b-amount, lp-tokens
  - Features: Proportional liquidity addition with slippage protection

- **`remove-liquidity`**: Removes liquidity from a pool
  - Parameters: pool-id, lp-tokens-to-burn
  - Returns: token-a-amount, token-b-amount
  - Burns: LP tokens in exchange for underlying assets

- **`swap-tokens`**: Executes token swaps using constant product formula
  - Parameters: pool-id, token-in-amount, min-token-out-amount, token-a-to-b
  - Returns: token-out-amount
  - Features: Slippage protection and fee deduction

#### Administrative Functions

- **`set-protocol-fee`**: Updates the protocol fee rate (owner only)
  - Parameters: new-fee-rate
  - Returns: boolean success
  - Constraint: Maximum 10% fee rate

### Read-Only Functions

- **`get-nft-listing`**: Retrieves NFT listing details
- **`get-liquidity-pool`**: Retrieves liquidity pool information
- **`get-user-lp-position`**: Gets user's LP token balance for a pool
- **`get-protocol-stats`**: Returns protocol-wide statistics
- **`get-swap-output`**: Calculates expected swap output amount
- **`get-contract-owner`**: Returns the contract owner address

### Error Codes

- `u100`: Owner only operation
- `u101`: Not token owner
- `u102`: Listing not found
- `u103`: Insufficient balance
- `u104`: Invalid amount
- `u105`: Pool not found
- `u106`: Insufficient liquidity
- `u107`: Slippage too high
- `u108`: Invalid token ID
- `u109`: Transfer failed

## Development

### Running Tests

```bash
# Run all tests
npm test

# Run tests with coverage and cost analysis
npm run test:report

# Watch mode for continuous testing
npm run test:watch
```

### Contract Verification

```bash
# Check contract syntax and semantics
clarinet check

# Deploy to local devnet
clarinet deploy --devnet

# Interactive REPL for testing
clarinet console
```

### Network Configuration

The project includes configuration for multiple networks:

- **Devnet**: Local development environment
- **Testnet**: Stacks testnet deployment
- **Mainnet**: Production Stacks network

Configuration files are located in the `settings/` directory.

## Deployment Guide

### Prerequisites for Deployment

1. **Stacks Account**: Set up a Stacks account with sufficient STX for deployment
2. **Network Selection**: Choose target network (devnet/testnet/mainnet)
3. **Environment Setup**: Configure network settings in appropriate TOML file

### Deployment Steps

1. **Configure Network Settings**:
```bash
# Edit the appropriate settings file
vim settings/Testnet.toml  # or Mainnet.toml
```

2. **Deploy Contract**:
```bash
# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

3. **Verify Deployment**:
```bash
# Check contract deployment status
clarinet console --testnet
```

### Post-Deployment Configuration

1. **Set Protocol Fee**: Configure initial protocol fee rate
2. **Transfer Ownership**: If needed, transfer contract ownership
3. **Initialize Pools**: Create initial liquidity pools
4. **Monitor Performance**: Set up monitoring for contract interactions

## Security Notes

### Smart Contract Security

- **Ownership Verification**: All NFT operations verify SIP-009 ownership
- **Escrow Protection**: NFTs are held in contract escrow during trading
- **Slippage Protection**: Minimum output validation prevents sandwich attacks
- **Access Control**: Administrative functions restricted to contract owner
- **Integer Overflow Protection**: Clarity's built-in overflow protection

### Recommended Security Practices

1. **Audit Requirements**: Conduct thorough security audits before mainnet deployment
2. **Gradual Rollout**: Start with limited functionality and gradually expand
3. **Monitor Transactions**: Implement transaction monitoring and alerting
4. **Fee Management**: Regularly review and adjust protocol fees
5. **Liquidity Monitoring**: Monitor pool liquidity levels and user activity

### Known Limitations

- **Simplified AMM**: Uses basic constant product formula (more sophisticated curves can be implemented)
- **Cross-Chain Verification**: Bridge functionality requires additional off-chain components
- **Price Oracle**: No built-in price oracle integration (external price feeds recommended)
- **MEV Protection**: Limited protection against MEV attacks (additional mechanisms may be needed)

### Emergency Procedures

- **Contract Pause**: Administrative functions allow protocol-level controls
- **Fee Adjustment**: Protocol fees can be adjusted to respond to market conditions
- **Liquidity Migration**: Users can remove liquidity at any time

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write comprehensive tests
4. Ensure all tests pass
5. Submit a pull request

## License

[Specify license - typically MIT or Apache 2.0]

## Support

For questions, issues, or contributions:
- GitHub Issues: Use the repository's issue tracker
- Documentation: Refer to Clarity and Stacks documentation
- Community: Join the Stacks community channels