# Resume Protocol

> "Trust is fragile. Verification is robust."

## Overview

Resume Protocol is a decentralized registry for peer-to-peer professional endorsements. It utilizes Soulbound Tokens (SBTs) to create a verifiable, non-transferable layer of professional reputation on the Ethereum blockchain (specifically designed for Base L2).

Unlike traditional resumes where claims are self-reported and unverified, the Resume Protocol ensures that every skill on a user's profile is cryptographically signed by a peer, an employer, or an educational institution.

## Core Philosophy

This protocol was engineered with three core values:

1. **Permanence**: Reputation is owned by the user, not a centralized server (LinkedIn/Upwork).
2. **Consent**: Endorsements are not automatic; they respect a "Pending" state until accepted by the recipient.
3. **Reliability**: Anti-spam mechanisms (Rate Limiting) are baked into the smart contract logic to preserve the signal-to-noise ratio.

## Architecture

The system is built on the ERC-721 standard, modified to be "Soulbound" (non-transferable).

### The Endorsement Lifecycle

```mermaid
graph LR
    A[Issuer] -- "endorsePeer()" --> B((Pending State))
    B -- "acceptEndorsement()" --> C{Active SBT}
    B -- "rejectEndorsement()" --> D[Burned]
    C -- "revokeEndorsement()" --> E[Revoked]
```

### Key Contracts

| Contract              | Description                                                                  |
| --------------------- | ---------------------------------------------------------------------------- |
| `ResumeProtocol.sol`  | The core logic handling minting, state transitions, and SBT enforcement.     |
| `IResumeProtocol.sol` | Interface definition for external integrations (like the Resume Integrator). |

## Technical Implementation

### Anti-Spam (Rate Limiting)

To prevent reputation flooding, the protocol enforces a cooldown period between endorsements issued by the same address.

```solidity
if (block.timestamp < lastEndorsementTimestamp[msg.sender] + RATE_LIMIT_COOLDOWN) {
    revert RateLimitExceeded();
}
```

### Soulbound Logic

We override the standard ERC-721 `_update` (or `transferFrom`) logic to strictly forbid token transfers. Once a reputation token lands in a wallet, it cannot be sold or moved.

## Development & Usage

This project uses Foundry as the development framework. To streamline workflows and ensure consistency, we rely on a robust Makefile.

### Prerequisites

- **Rust**
- **Foundry**
- **make** (Standard on Linux/macOS; use WSL for Windows)

### 1. Build

Compile the smart contracts and generate artifacts.

```bash
make build
```

### 2. Test (Rigorous Engineering)

We rely on unit tests, fuzzing, and invariant testing to ensure protocol security.

**Run Full Test Suite:**

```bash
make test
```

**Run Fuzz Tests:**
(Simulates 10,000 random inputs to find edge cases)

```bash
make fuzz
```

**View Gas Reports:**

```bash
make test-gas
```

### 3. Deploy

We utilize `make` commands to handle the complexity of deployment scripts and flag management.

**Local Development (Anvil):**

```bash
# Terminal 1: Start the node
make anvil

# Terminal 2: Deploy contract
make deploy-anvil
```

**Base Testnet (Sepolia):**

```bash
make deploy-testnet
```

_Note: Ensure your `.env` file contains `BASE_TESTNET_RPC` and `BASE_TESTNET_PRIVATE_KEY`._

### 4. Utilities

Format code, update dependencies, or view configuration.

```bash
make help
```

## Verification

The contract is designed to be easily indexed. All state changes emit indexed events:

- `EndorsementMinted`
- `EndorsementAccepted`
- `EndorsementRevoked`

Developers should refer to the **[Resume Integrator](https://github.com/obinnafranklinduru/resume-integrator)** repository for a reference implementation of a client-side indexer.

## License

Distributed under the MIT License.
