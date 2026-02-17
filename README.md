# DistributeDAO

A profit-sharing protocol built on the Stacks blockchain that enables on-chain STX reward distribution to registered participants through tokenized reward claims and automated distribution mechanics.

---

## Table of Contents

- [Description](#description)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Project Structure](#project-structure)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Error Codes](#error-codes)
- [Deployment Guide](#deployment-guide)
- [Testing](#testing)
- [Security Notes](#security-notes)

---

## Description

DistributeDAO is a Clarity smart contract that implements a trustless, on-chain profit-sharing mechanism on the Stacks blockchain. An administrator deposits STX rewards into the contract, which are then distributed proportionally to registered participants based on their assigned share weights. Each participant holds a fungible governance token (`distribute-dao-token`) that represents their proportional stake in the DAO. Distribution occurs in discrete rounds, each tracked independently to prevent double-claiming. Unclaimed STX at round end remains in the contract and can be rolled over into future rounds by the owner.

---

## Features

- **Proportional reward distribution** - STX rewards are allocated proportionally to each participant's share weight relative to the total shares outstanding.
- **Tokenized share representation** - Each participant's stake is backed by a native fungible token (`distribute-dao-token`), providing a transparent on-chain record of ownership weight.
- **Round-based distribution** - Rewards are distributed in sequential, numbered rounds. Each round is independently tracked, ensuring clean accounting and preventing double-claims across rounds.
- **Claim-at-will mechanics** - Registered participants can claim their allocated STX at any time while a round is active, without requiring coordination with other participants.
- **Share weight adjustability** - The contract owner can update any participant's share weight between rounds, with DAO token balances automatically minted or burned to reflect the change.
- **Unclaimed reward recovery** - After a round is finalized, the contract owner can withdraw unclaimed STX and roll it into subsequent distribution rounds.
- **Immutable claim history** - All claims are permanently recorded on-chain per round and per participant, providing a complete audit trail.
- **Pending reward preview** - A read-only function allows participants to preview their pending payout for the active round without submitting a transaction.
- **Full contract state visibility** - A single read-only call exposes the complete current state of the contract, including balances, round status, and cumulative totals.

---

## Technical Specifications

| Property | Value |
|---|---|
| Blockchain | Stacks |
| Language | Clarity 3 |
| Epoch | Latest (Stacks 3.x) |
| Fungible Token | `distribute-dao-token` |
| STX Denomination | Microstacks (1 STX = 1,000,000 uSTX) |
| Contract Name | `DistributeDAO` |
| Clarinet SDK | `@hirosystems/clarinet-sdk` v3.6.0 |
| Test Framework | Vitest v3.x with `vitest-environment-clarinet` |
| Node SDK | `@stacks/transactions` v7.2.0 |

### Data Storage

| Map / Variable | Type | Purpose |
|---|---|---|
| `total-shares` | `uint` (data-var) | Cumulative share weight across all participants |
| `current-round` | `uint` (data-var) | Monotonically incrementing round counter |
| `round-active` | `bool` (data-var) | Whether a distribution round is currently open |
| `round-reward-pool` | `uint` (data-var) | STX amount deposited into the current round |
| `total-distributed` | `uint` (data-var) | Cumulative STX distributed across all finalized rounds |
| `participants` | `map<principal, {shares, registered-at-block}>` | Participant registry |
| `round-claims` | `map<{round-id, participant}, {claimed, amount}>` | Per-round claim records |
| `round-info` | `map<uint, {reward-pool, total-shares, start-block, end-block, finalized}>` | Per-round metadata |

---

## Project Structure

```
DistributeDAO/
├── README.md
├── .gitignore
└── DistributeDAO_contract/
    ├── Clarinet.toml                  # Project configuration
    ├── package.json                   # Node.js test dependencies
    ├── tsconfig.json                  # TypeScript configuration
    ├── vitest.config.js               # Vitest test runner configuration
    ├── contracts/
    │   └── DistributeDAO.clar         # Main smart contract
    ├── tests/
    │   └── DistributeDAO.test.ts      # Contract test suite
    └── settings/
        ├── Devnet.toml                # Local development network config
        ├── Testnet.toml               # Testnet deployment config
        └── Mainnet.toml               # Mainnet deployment config
```

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.x or later
- [Node.js](https://nodejs.org/) v18 or later
- [npm](https://www.npmjs.com/) v9 or later

### Install Clarinet

```bash
# macOS via Homebrew
brew install clarinet

# Or via cargo
cargo install clarinet
```

### Clone and Set Up

```bash
git clone <repository-url>
cd DistributeDAO/DistributeDAO_contract
npm install
```

### Verify Contract Syntax

```bash
clarinet check
```

---

## Usage Examples

The following examples use the Clarinet console (`clarinet console`) for interactive testing against a local simulated network.

### 1. Register Participants

The contract owner registers participants and assigns share weights. A participant with 300 shares out of a total of 1000 would receive 30% of any reward pool.

```clarity
;; Register three participants with share weights
(contract-call? .DistributeDAO register-participant 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5 u300)
(contract-call? .DistributeDAO register-participant 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG u500)
(contract-call? .DistributeDAO register-participant 'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC u200)
```

### 2. Start a Distribution Round

The owner deposits STX (in microstacks) to open a new round. The example below deposits 10 STX.

```clarity
;; Start round 1 with a 10 STX reward pool (10_000_000 microstacks)
(contract-call? .DistributeDAO start-distribution-round u10000000)
```

### 3. Check Pending Reward

A participant can preview their allocation before claiming.

```clarity
;; Check pending reward for a participant
(contract-call? .DistributeDAO calculate-pending-reward
  'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
;; => (ok u3000000)  ;; 3 STX (300/1000 * 10 STX)
```

### 4. Claim Reward

Each participant claims their own reward by calling the contract from their principal.

```clarity
;; Called by the participant (tx-sender = participant's principal)
(contract-call? .DistributeDAO claim-reward)
;; => (ok u3000000)  ;; Returns the amount of microstacks transferred
```

### 5. Finalize the Round

Once all participants have claimed (or the owner decides to close the round), the owner finalizes it.

```clarity
(contract-call? .DistributeDAO finalize-round)
;; => (ok true)
```

### 6. Withdraw Unclaimed STX

If any participants did not claim before finalization, the owner can recover the remaining balance.

```clarity
;; Withdraw 2 STX of unclaimed rewards (2_000_000 microstacks)
(contract-call? .DistributeDAO withdraw-unclaimed u2000000)
;; => (ok true)
```

### 7. Query Contract State

```clarity
(contract-call? .DistributeDAO get-contract-state)
;; => {
;;      total-shares: u1000,
;;      current-round: u1,
;;      round-active: false,
;;      round-reward-pool: u0,
;;      total-distributed: u10000000,
;;      contract-balance: u0
;;    }
```

### 8. Update a Participant's Shares

Share weights can be adjusted between rounds. Token balances are automatically reconciled.

```clarity
;; Increase wallet_1's shares from 300 to 400 (no active round required)
(contract-call? .DistributeDAO update-participant-shares
  'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5 u400)
```

---

## Contract Functions

### Public Functions

All state-mutating functions require a transaction and may return an error response.

---

#### `register-participant`

Registers a new principal as a participant and assigns their initial share weight. Mints an equivalent number of `distribute-dao-token` to the participant.

**Authorization:** Contract owner only.

**Parameters:**

| Parameter | Type | Description |
|---|---|---|
| `participant` | `principal` | The Stacks address to register |
| `shares` | `uint` | Initial share weight (must be greater than 0) |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-ZERO-SHARES`, `ERR-ALREADY-REGISTERED`

---

#### `update-participant-shares`

Adjusts the share weight of an already-registered participant. Cannot be called while a round is active. Mints or burns `distribute-dao-token` to match the new share weight.

**Authorization:** Contract owner only. No active round.

**Parameters:**

| Parameter | Type | Description |
|---|---|---|
| `participant` | `principal` | The registered participant to update |
| `new-shares` | `uint` | New share weight (must be greater than 0) |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-ROUND-ACTIVE`, `ERR-ZERO-SHARES`, `ERR-NOT-REGISTERED`

---

#### `start-distribution-round`

Opens a new distribution round. Increments the round counter, transfers the specified STX reward from the caller into the contract, and records round metadata. At least one participant with shares must be registered before a round can start.

**Authorization:** Contract owner only. No active round.

**Parameters:**

| Parameter | Type | Description |
|---|---|---|
| `reward-amount` | `uint` | STX to deposit in microstacks (must be greater than 0) |

**Returns:** `(ok <new-round-id>)` on success.

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-ROUND-ACTIVE`, `ERR-ZERO-AMOUNT`, `ERR-ZERO-SHARES`

---

#### `claim-reward`

Allows the calling principal (as `tx-sender`) to claim their proportional STX reward for the currently active round. The payout is calculated as `(participant-shares * reward-pool) / total-shares-at-round-start`. Can only be called once per participant per round.

**Authorization:** Any registered participant.

**Parameters:** None. The caller's principal is used automatically.

**Returns:** `(ok <payout-amount>)` in microstacks on success.

**Errors:** `ERR-NOT-REGISTERED`, `ERR-NO-ACTIVE-ROUND`, `ERR-ALREADY-CLAIMED`, `ERR-ZERO-AMOUNT`

---

#### `finalize-round`

Closes the currently active distribution round. Records the block height at finalization, marks the round as finalized, and adds the full reward pool to the cumulative `total-distributed` counter. Any unclaimed STX remains in the contract.

**Authorization:** Contract owner only. Round must be active.

**Parameters:** None.

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-NO-ACTIVE-ROUND`

---

#### `withdraw-unclaimed`

Transfers a specified amount of STX from the contract balance to the contract owner. Intended for recovering unclaimed rewards after round finalization. Cannot be called while a round is active.

**Authorization:** Contract owner only. No active round.

**Parameters:**

| Parameter | Type | Description |
|---|---|---|
| `amount` | `uint` | Amount to withdraw in microstacks |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-ROUND-ACTIVE`, `ERR-ZERO-AMOUNT`, `ERR-INSUFFICIENT-BALANCE`

---

### Read-Only Functions

Read-only functions do not require a transaction and can be called for free.

---

#### `get-participant`

Returns the share weight and registration block for a given principal.

**Parameters:**

| Parameter | Type | Description |
|---|---|---|
| `participant` | `principal` | The address to look up |

**Returns:** `(some {shares: uint, registered-at-block: uint})` or `none` if not registered.

---

#### `get-round-info`

Returns metadata for a specific historical or current distribution round.

**Parameters:**

| Parameter | Type | Description |
|---|---|---|
| `round-id` | `uint` | The round number to query |

**Returns:** `(some {reward-pool, total-shares, start-block, end-block, finalized})` or `none`.

---

#### `get-claim-status`

Returns whether a participant has claimed in a given round and the amount they received. Defaults to `{claimed: false, amount: u0}` if no claim record exists.

**Parameters:**

| Parameter | Type | Description |
|---|---|---|
| `round-id` | `uint` | The round to query |
| `participant` | `principal` | The participant to check |

**Returns:** `{claimed: bool, amount: uint}`

---

#### `get-contract-state`

Returns a snapshot of all global state variables and the current contract STX balance.

**Parameters:** None.

**Returns:**
```
{
  total-shares:      uint,
  current-round:     uint,
  round-active:      bool,
  round-reward-pool: uint,
  total-distributed: uint,
  contract-balance:  uint
}
```

---

#### `get-token-balance`

Returns the `distribute-dao-token` balance for any principal, which equals their current share weight.

**Parameters:**

| Parameter | Type | Description |
|---|---|---|
| `holder` | `principal` | The address to query |

**Returns:** `uint`

---

#### `calculate-pending-reward`

Calculates the STX payout a participant would receive if they called `claim-reward` right now, without executing the claim. Returns `(ok u0)` if the participant has already claimed, if no round is active, or if the participant is not registered.

**Parameters:**

| Parameter | Type | Description |
|---|---|---|
| `participant` | `principal` | The participant to calculate for |

**Returns:** `(ok uint)` representing the pending payout in microstacks.

---

## Error Codes

| Code | Constant | Trigger Condition |
|---|---|---|
| `u100` | `ERR-NOT-AUTHORIZED` | Caller is not the contract owner |
| `u101` | `ERR-ALREADY-REGISTERED` | Principal is already in the participant registry |
| `u102` | `ERR-NOT-REGISTERED` | Principal is not in the participant registry |
| `u103` | `ERR-ZERO-AMOUNT` | A required amount parameter is zero |
| `u104` | `ERR-NO-ACTIVE-ROUND` | Operation requires an active round but none exists |
| `u105` | `ERR-ROUND-ACTIVE` | Operation is prohibited while a round is active |
| `u106` | `ERR-ALREADY-CLAIMED` | Participant has already claimed in this round |
| `u107` | `ERR-INSUFFICIENT-BALANCE` | Contract does not hold enough STX for the requested withdrawal |
| `u108` | `ERR-ZERO-SHARES` | A required shares parameter is zero |
| `u109` | `ERR-TRANSFER-FAILED` | STX transfer did not succeed |
| `u110` | `ERR-INVALID-PARTICIPANT` | Reserved for invalid participant reference |

---

## Deployment Guide

### Devnet (Local Development)

Start a local Stacks devnet environment using Clarinet:

```bash
cd DistributeDAO_contract
clarinet devnet start
```

The deployer account and prefunded wallets are defined in `settings/Devnet.toml`. The deployer address is `ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM` by default.

### Testnet Deployment

1. Configure your deployer account credentials in `settings/Testnet.toml`.
2. Ensure the deployer account holds sufficient STX for deployment fees (obtain testnet STX from the [Stacks testnet faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet)).
3. Deploy:

```bash
clarinet deployments apply --devnet     # local devnet
clarinet deployments apply --testnet    # public testnet
```

Alternatively, deploy directly via the Hiro Web Wallet or the [Stacks Explorer Sandbox](https://explorer.hiro.so/sandbox/deploy?chain=testnet) by pasting the contract source.

### Mainnet Deployment

1. Configure your mainnet deployer credentials in `settings/Mainnet.toml`.
2. Ensure the deployer holds sufficient STX for the deployment transaction fee (typically 0.5–2 STX depending on contract size and network congestion).
3. Deploy:

```bash
clarinet deployments apply --mainnet
```

4. After deployment, verify the contract on the [Stacks Explorer](https://explorer.hiro.so/).

### Post-Deployment Checklist

- [ ] Confirm the contract is visible on the Stacks Explorer.
- [ ] Verify `CONTRACT-OWNER` is set to the intended deployer address.
- [ ] Call `get-contract-state` to confirm initial state (`current-round: u0`, `round-active: false`).
- [ ] Register at least one participant before starting the first distribution round.
- [ ] Test a full round lifecycle on testnet before mainnet deployment.

---

## Testing

Tests use the Clarinet JS SDK with the Vitest framework.

```bash
cd DistributeDAO_contract

# Run all tests once
npm test

# Run tests with coverage and cost reports
npm run test:report

# Watch mode: re-run tests on file changes
npm run test:watch
```

The test environment automatically bootstraps a simulated Stacks blockchain via `vitest-environment-clarinet`, making all contract functions available for unit testing without requiring a running node.

Test files are located in `tests/DistributeDAO.test.ts`. Refer to the [Clarinet JS SDK documentation](https://docs.hiro.so/stacks/clarinet-js-sdk) for guidance on writing additional test cases.

---

## Security Notes

**Owner privilege is absolute.** The `CONTRACT-OWNER` constant is set to `tx-sender` at deployment time and is immutable. All administrative functions — participant registration, share updates, round management, and withdrawal — are gated exclusively to this address. Compromise of the deployer key grants full control of the contract.

**No owner transfer mechanism.** The contract does not include a function to transfer ownership to a new principal. If the owner key is lost or compromised, the administrative functions of the contract become permanently inaccessible or unrecoverable, respectively.

**Integer division truncation.** Payout calculation uses integer division: `(shares * pool) / total-shares`. Due to truncation, the sum of all individual payouts may be slightly less than the total reward pool. The dust amount remains in the contract and can be withdrawn by the owner after finalization.

**Round snapshot semantics.** A participant's share weight is snapshotted at the moment `start-distribution-round` is called. Share updates made after a round starts do not affect that round's allocation, and updates are blocked while a round is active by design.

**No time-lock on rounds.** There is no minimum or maximum duration for a distribution round. The owner can finalize a round at any time, potentially before all participants have had the opportunity to claim. Participants should monitor active rounds and claim promptly.

**Unclaimed STX is not burned.** Finalization does not automatically return or destroy unclaimed STX. It remains in the contract until explicitly withdrawn via `withdraw-unclaimed`. The `total-distributed` counter reflects the full round pool regardless of how much was actually claimed, which may cause the reported figure to exceed actual STX transferred to participants.

**No re-entrancy risk in Clarity.** Clarity's post-condition model and lack of dynamic dispatch eliminate re-entrancy attack vectors that are common in EVM-based contracts. All STX transfers use native `stx-transfer?` and `as-contract` patterns, which are safe by design.

**Participant addresses are not validated beyond registration.** The contract does not verify that a registered principal corresponds to an active Stacks address or that the address can sign transactions. Registering an unreachable address will permanently lock that portion of every reward pool.

**Audit recommendation.** This contract has not undergone a formal third-party security audit. Before deploying to mainnet with significant value at stake, a professional audit is strongly recommended.
