
ProofDrop is a decentralized delivery verification system that provides cryptographic proof of delivery using blockchain technology. The system enables secure, transparent, and immutable tracking of package deliveries with multi-party verification.

## Overview

ProofDrop creates a trustless environment for delivery verification by recording delivery events on the Stacks blockchain. Each delivery is tracked with cryptographic signatures, timestamps, and proof submission by authorized parties.

## Core Features

- **Package Registration**: Senders can register packages with recipient details and delivery requirements
- **Carrier Assignment**: Authorized carriers can be assigned to deliver packages
- **Cryptographic Proof Submission**: Carriers submit delivery proof with hash verification
- **Multi-Party Confirmation**: Recipients can confirm or dispute deliveries
- **Escrow Management**: Optional STX token escrow held until successful delivery
- **Delivery Status Tracking**: Real-time status updates throughout the delivery lifecycle
- **Dispute Resolution**: Built-in dispute mechanism with arbitration support
- **Delivery History**: Complete immutable history of all delivery events

## Smart Contract

The `delivery-verification` contract manages the entire delivery lifecycle with the following capabilities:

### Data Structures
- Package records with sender, recipient, carrier, and delivery details
- Delivery proofs with cryptographic hash verification
- Status tracking (pending, in-transit, delivered, confirmed, disputed)
- Escrow management for payment protection

### Key Functions
- `register-package`: Create new delivery requests
- `assign-carrier`: Authorize carriers for specific deliveries
- `submit-delivery-proof`: Submit cryptographic proof of delivery
- `confirm-delivery`: Recipient confirms successful delivery
- `dispute-delivery`: Initiate dispute resolution process
- `release-escrow`: Automated escrow release upon confirmation

## Project Structure

```
proofdrop/
├── contracts/
│   └── delivery-verification.clar
├── tests/
│   └── delivery-verification.test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── docs/
│   ├── pr-title.txt
│   ├── pr-description.md
│   └── commit-message.txt
├── Clarinet.toml
├── package.json
└── README.md
```

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm

### Installation

```bash
cd proofdrop
clarinet check
```

### Testing

```bash
clarinet test
```

## Usage Examples

### Register a Package
```clarity
(contract-call? .delivery-verification register-package
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; recipient
  "QmX1234..."                                    ;; delivery metadata hash
  u1000000)                                       ;; escrow amount
```

### Submit Delivery Proof
```clarity
(contract-call? .delivery-verification submit-delivery-proof
  u1                                              ;; package-id
  "0xabcdef..."                                   ;; proof-hash
  "Delivered at front door, signed by recipient") ;; delivery-notes
```

### Confirm Delivery
```clarity
(contract-call? .delivery-verification confirm-delivery u1)
```

## Security Features

- Principal-based access control
- Cryptographic hash verification
- Immutable delivery records
- Escrow protection
- Dispute resolution mechanism

## License

MIT License

## Contributing

Contributions are welcome! Please feel free to submit pull requests.
