# PolicyVote

Community voting protocol for content policy decisions with transparent dispute resolution and stake-weighted moderation enforcement mechanisms.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

## Overview

PolicyVote is a decentralized governance smart contract built on the Stacks blockchain using the Clarity programming language. It enables communities to create, vote on, and enforce content policy decisions through a transparent, stake-weighted voting mechanism. The protocol includes built-in dispute resolution capabilities and a moderation system to ensure fair and accountable governance.

## Features

### Stake-Weighted Voting
- Users stake STX tokens to participate in governance
- Voting power is calculated based on stake amount and accumulated reputation
- Vote weight formula: `stake + (stake * reputation / 100)`
- Minimum stake requirement of 1 STX to participate

### Policy Proposal Lifecycle
- **Draft**: Initial proposal creation
- **Voting**: Active voting period (~1 day / 144 blocks)
- **Approved/Rejected**: Final outcome based on votes and quorum
- **Disputed**: Under dispute resolution
- **Resolved**: Dispute concluded

### Transparent Dispute Resolution
- Any stakeholder can challenge approved or rejected proposals
- Requires 2x minimum stake to file a dispute
- Dispute resolution period of ~12 hours (72 blocks)
- Community votes to uphold or overturn original decision
- Challenger reputation adjusted based on dispute outcome

### Reputation System
- Users earn reputation for successful proposals (+5 points)
- Successful dispute challenges award +10 reputation
- Failed disputes penalize -5 reputation
- Reputation boosts voting power over time

### Moderation Framework
- Admin-appointed moderators with tracked actions
- All moderation actions logged on-chain for transparency
- Moderators can take emergency actions on proposals

### Quorum Requirements
- 20% of total staked tokens required for valid outcomes
- Ensures meaningful community participation in decisions

## Technical Specifications

| Parameter | Value | Description |
|-----------|-------|-------------|
| Blockchain | Stacks | Bitcoin Layer 2 |
| Language | Clarity | Decidable smart contract language |
| Version | 1.0.0 | Current contract version |
| Minimum Stake | 1,000,000 microSTX (1 STX) | Required to participate |
| Voting Period | 144 blocks | ~24 hours |
| Dispute Period | 72 blocks | ~12 hours |
| Quorum | 20% | Of total staked tokens |
| Dispute Stake Multiplier | 2x | Minimum stake to file dispute |

### Status Codes

| Status | Code | Description |
|--------|------|-------------|
| Draft | 0 | Proposal created, not yet active |
| Voting | 1 | Active voting period |
| Approved | 2 | Proposal passed |
| Rejected | 3 | Proposal failed |
| Disputed | 4 | Under dispute review |
| Resolved | 5 | Dispute concluded |

### Error Codes

| Error | Code | Description |
|-------|------|-------------|
| ERR-NOT-AUTHORIZED | u100 | Caller lacks permission |
| ERR-ALREADY-EXISTS | u101 | Resource already exists |
| ERR-NOT-FOUND | u102 | Resource not found |
| ERR-INVALID-STATUS | u103 | Invalid status transition |
| ERR-VOTING-CLOSED | u104 | Voting period ended |
| ERR-VOTING-ACTIVE | u105 | Voting still in progress |
| ERR-ALREADY-VOTED | u106 | User already voted |
| ERR-INSUFFICIENT-STAKE | u107 | Not enough stake |
| ERR-INVALID-AMOUNT | u108 | Invalid amount specified |
| ERR-DISPUTE-EXISTS | u109 | Dispute already filed |
| ERR-NO-DISPUTE | u110 | No dispute exists |
| ERR-COOLDOWN-ACTIVE | u111 | Cooldown period active |
| ERR-SELF-VOTE | u112 | Cannot vote on own proposal |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) - For deployment
- Node.js v16+ (optional, for testing utilities)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/PolicyVote.git
cd PolicyVote
```

2. Install Clarinet (if not already installed):
```bash
# macOS
brew install clarinet

# Linux/Windows
# See https://github.com/hirosystems/clarinet#installation
```

3. Verify installation:
```bash
cd PolicyVote_contract
clarinet check
```

4. Run tests:
```bash
clarinet test
```

## Usage Examples

### Staking Tokens

Stake STX to participate in governance:

```clarity
;; Stake 10 STX (10,000,000 microSTX)
(contract-call? .PolicyVote stake-tokens u10000000)
```

### Creating a Proposal

Create a new policy proposal:

```clarity
(contract-call? .PolicyVote create-proposal
    "Content Moderation Guidelines"
    "Establish clear guidelines for acceptable content including restrictions on spam, harassment, and misinformation. All violations will result in content removal."
    "moderation")
```

### Starting Voting

Initiate the voting period for a proposal:

```clarity
;; Start voting on proposal ID 0
(contract-call? .PolicyVote start-voting u0)
```

### Casting a Vote

Vote on an active proposal:

```clarity
;; Vote in favor of proposal ID 0
(contract-call? .PolicyVote cast-vote u0 true)

;; Vote against proposal ID 0
(contract-call? .PolicyVote cast-vote u0 false)
```

### Finalizing a Proposal

Finalize after voting period ends:

```clarity
(contract-call? .PolicyVote finalize-proposal u0)
```

### Filing a Dispute

Challenge an approved or rejected proposal:

```clarity
(contract-call? .PolicyVote create-dispute u0
    "The voting process was manipulated. Evidence shows coordinated voting from multiple accounts controlled by a single entity.")
```

### Voting on a Dispute

Participate in dispute resolution:

```clarity
;; Vote to uphold original decision
(contract-call? .PolicyVote vote-on-dispute u0 true)

;; Vote to overturn original decision
(contract-call? .PolicyVote vote-on-dispute u0 false)
```

### Reading Contract State

Query proposal information:

```clarity
;; Get proposal details
(contract-call? .PolicyVote get-proposal u0)

;; Get user stake information
(contract-call? .PolicyVote get-user-stake tx-sender)

;; Get current vote weight
(contract-call? .PolicyVote get-vote-weight tx-sender)

;; Check if user has voted
(contract-call? .PolicyVote has-voted u0 tx-sender)

;; Get total staked in protocol
(contract-call? .PolicyVote get-total-staked)
```

## Contract Functions

### Public Functions

#### Staking

| Function | Parameters | Description |
|----------|------------|-------------|
| `stake-tokens` | `amount: uint` | Stake STX tokens for voting power |
| `unstake-tokens` | `amount: uint` | Withdraw staked tokens (if not locked) |

#### Proposals

| Function | Parameters | Description |
|----------|------------|-------------|
| `create-proposal` | `title: string-ascii, description: string-ascii, category: string-ascii` | Create a new policy proposal |
| `start-voting` | `proposal-id: uint` | Begin voting period (creator or admin) |
| `cast-vote` | `proposal-id: uint, vote-for: bool` | Cast stake-weighted vote |
| `finalize-proposal` | `proposal-id: uint` | Finalize after voting ends |

#### Disputes

| Function | Parameters | Description |
|----------|------------|-------------|
| `create-dispute` | `proposal-id: uint, reason: string-ascii` | Challenge a proposal outcome |
| `vote-on-dispute` | `dispute-id: uint, vote-uphold: bool` | Vote on dispute resolution |
| `resolve-dispute` | `dispute-id: uint` | Finalize dispute after period ends |

#### Moderation

| Function | Parameters | Description |
|----------|------------|-------------|
| `appoint-moderator` | `moderator: principal` | Add moderator (admin only) |
| `remove-moderator` | `moderator: principal` | Remove moderator (admin only) |
| `moderate-proposal` | `proposal-id: uint, action-type: string-ascii, reason: string-ascii` | Log moderation action |

#### Administration

| Function | Parameters | Description |
|----------|------------|-------------|
| `transfer-admin` | `new-admin: principal` | Transfer admin role |
| `set-protocol-enabled` | `enabled: bool` | Enable/disable protocol |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-proposal` | `proposal-id: uint` | Proposal details |
| `get-user-stake` | `user: principal` | Stake information |
| `get-user-vote` | `proposal-id: uint, voter: principal` | Vote details |
| `get-dispute` | `dispute-id: uint` | Dispute details |
| `get-proposal-dispute` | `proposal-id: uint` | Associated dispute |
| `get-dispute-vote` | `dispute-id: uint, voter: principal` | Dispute vote details |
| `get-moderator` | `moderator: principal` | Moderator information |
| `get-moderation-action` | `action-id: uint` | Moderation action log |
| `get-total-staked` | - | Total STX staked |
| `get-proposal-count` | - | Number of proposals |
| `get-dispute-count` | - | Number of disputes |
| `is-protocol-enabled` | - | Protocol status |
| `get-admin` | - | Admin principal |
| `get-vote-weight` | `user: principal` | Calculated vote weight |
| `has-voted` | `proposal-id: uint, voter: principal` | Vote status |
| `has-voted-dispute` | `dispute-id: uint, voter: principal` | Dispute vote status |
| `get-proposal-status-name` | `status: uint` | Status as string |

## Deployment Guide

### Testnet Deployment

1. Configure your deployment wallet in `Clarinet.toml`:
```toml
[network]
name = "testnet"

[accounts.deployer]
mnemonic = "your testnet mnemonic"
```

2. Deploy to testnet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Ensure thorough testing on testnet
2. Update deployment configuration for mainnet:
```bash
clarinet deployments generate --mainnet
```

3. Review the deployment plan carefully
4. Execute mainnet deployment:
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment

1. Verify contract deployment:
```bash
stx call_read_only_function <contract-address> PolicyVote get-admin
```

2. Initialize moderators if needed:
```bash
stx call_contract_func <contract-address> PolicyVote appoint-moderator <moderator-address>
```

## Security Notes

### Access Control
- **Admin functions** are restricted to the contract administrator
- **Moderator functions** require active moderator status
- Admin role can be transferred but action is irreversible
- Protocol can be emergency-disabled by admin

### Stake Locking
- Stakes are locked during active voting participation
- Locked stakes cannot be withdrawn until the voting or dispute period ends
- This prevents vote manipulation through stake movement

### Self-Voting Prevention
- Proposal creators cannot vote on their own proposals
- Dispute challengers cannot vote on their own disputes
- Prevents gaming of the voting system

### Quorum Protection
- 20% quorum requirement prevents minority capture
- Proposals without sufficient participation are rejected
- Ensures meaningful community consensus

### Dispute Mechanics
- Higher stake requirement (2x) to file disputes deters frivolous challenges
- Only one dispute allowed per proposal
- Reputation penalties for failed disputes discourage abuse

### Best Practices
- Always verify contract address before interacting
- Double-check stake amounts (values are in microSTX)
- Review proposal content thoroughly before voting
- Monitor voting periods to ensure timely participation
- Keep private keys secure; never share mnemonics

### Audit Status
This contract should undergo professional security audit before mainnet deployment. Key areas for review:
- STX transfer mechanics in stake/unstake functions
- Vote weight calculation accuracy
- State transition logic in proposal lifecycle
- Dispute resolution edge cases

## License

MIT License - See LICENSE file for details.

## Contributing

Contributions are welcome. Please submit issues and pull requests through the project repository.

---

Built with Clarity on Stacks
