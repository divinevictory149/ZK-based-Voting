# 🗳️ ZK-Based Voting Smart Contract

A privacy-preserving voting system built on Stacks blockchain using Clarity smart contracts. This system implements anonymous voting with verifiable results through commitment-reveal schemes and nullifier-based double-spending prevention.

## ✨ Features

- 🔒 **Anonymous Voting**: Vote commitments hide voter choices during voting period
- 🛡️ **Double-Spending Prevention**: Nullifier system prevents multiple votes from same user  
- ⏰ **Two-Phase Voting**: Commit phase for privacy, reveal phase for transparency
- 👥 **Voter Registration**: Only registered voters can participate
- 📊 **Verifiable Results**: All votes are cryptographically verifiable
- 🚨 **Emergency Controls**: Contract owner can emergency-end polls if needed
- 🤝 **Vote Delegation**: Delegate voting power to trusted representatives with circular delegation protection

## 🏗️ Contract Architecture

### Core Components

- **Commit-Reveal Scheme**: Voters commit to encrypted votes, then reveal them later
- **Nullifier System**: Prevents double voting using unique nullifiers per vote
- **Voter Registration**: Whitelist-based voter eligibility
- **Multi-Phase Voting**: Separate voting and revealing periods
- **Delegation System**: Transfer voting power to representatives with anti-circular protection

### Data Structures

- `polls`: Store poll metadata and configuration
- `poll-results`: Vote tallies for each poll option
- `vote-commitments`: Encrypted voter commitments
- `voter-nullifiers`: Used nullifiers to prevent double-voting
- `registered-voters`: Eligible voters for each poll
- `vote-delegations`: Delegation mappings between delegators and delegates
- `delegation-power`: Tracks accumulated voting power per delegate

## 🚀 Usage

### Creating a Poll

```clarity
(contract-call? .zk-based-voting create-poll 
    "Should we implement feature X?" 
    (list "Yes" "No" "Abstain")
    u1000  ;; voting duration in blocks
    u500   ;; reveal duration in blocks  
    (list 'ST1VOTER1 'ST2VOTER2 'ST3VOTER3))
```

### Committing a Vote

```clarity
;; Generate commitment locally: keccak256(vote-option + nonce)
(contract-call? .zk-based-voting commit-vote 
    u0  ;; poll-id
    0x1234567890abcdef...)  ;; commitment hash
```

### Revealing a Vote

```clarity
(contract-call? .zk-based-voting reveal-vote
    u0  ;; poll-id
    u1  ;; vote option (0-indexed)
    0xabcdef...  ;; nonce used in commitment
    0x9876543210...)  ;; unique nullifier
```

### Delegating Voting Power

```clarity
(contract-call? .zk-based-voting delegate-vote 
    u0  ;; poll-id
    'ST1DELEGATE)  ;; delegate principal
```

### Revoking Delegation

```clarity
(contract-call? .zk-based-voting revoke-delegation u0)
```

### Checking Results

```clarity
(contract-call? .zk-based-voting get-poll-results u0)
```

### Checking Voting Power

```clarity
(contract-call? .zk-based-voting get-total-voting-power u0 'ST1VOTER)
```

## 📋 Contract Functions

### Public Functions

| Function | Description |
|----------|-------------|
| `create-poll` | Create new poll with options and voter list |
| `register-additional-voters` | Add more voters to existing poll |
| `commit-vote` | Submit encrypted vote commitment |
| `reveal-vote` | Reveal vote with proof of commitment |
| `finalize-poll` | Mark poll as complete after reveal period |
| `emergency-end-poll` | Emergency poll termination (owner only) |
| `delegate-vote` | Delegate voting power to another voter |
| `revoke-delegation` | Revoke active delegation |

### Read-Only Functions  

| Function | Description |
|----------|-------------|
| `get-poll` | Get poll details and metadata |
| `get-poll-results` | Get vote tallies for poll |
| `get-commitment` | Get voter's commitment data |
| `get-registered-voters` | Get list of eligible voters |
| `has-voted` | Check if user has revealed their vote |
| `is-poll-active` | Check if poll is in voting phase |
| `is-reveal-period` | Check if poll is in reveal phase |
| `get-poll-status` | Get current poll status |
| `get-current-poll-id` | Get next poll ID counter |
| `get-delegation` | Get delegation info for a voter |
| `get-delegation-power` | Get accumulated delegated power |
| `get-total-voting-power` | Get total voting power (own + delegated) |

## 🔐 Privacy Features

### Commitment Scheme
```
commitment = keccak256(vote_option || nonce)
```

### Nullifier System
Each vote must include a unique nullifier to prevent double-spending:
```
nullifier = keccak256(voter_secret || poll_id)
```

### Delegation System
Voters can delegate their voting power to trusted representatives:
- **Delegated votes** count with multiplier when delegate reveals their vote
- **Circular delegation prevention** ensures no A→B→A loops
- **Revocable** at any time during voting period
- **Weighted voting** automatically applied during reveal phase

## 🏃‍♂️ Quick Start

1. **Deploy Contract**
   ```bash
   clarinet deployments apply
   ```

2. **Create Test Poll**
   ```bash
   clarinet console
   (contract-call? .zk-based-voting create-poll "Test Poll" (list "Option A" "Option B") u100 u50 (list tx-sender))
   ```

3. **Generate Commitment**
   ```javascript
   // Off-chain: generate commitment
   const vote = 0; // voting for option A
   const nonce = crypto.randomBytes(32);
   const commitment = keccak256(Buffer.concat([Buffer.from([vote]), nonce]));
   ```

4. **Submit Vote**
   ```bash
   (contract-call? .zk-based-voting commit-vote u0 commitment)
   ```

5. **Wait for Reveal Period & Reveal**
   ```bash
   (contract-call? .zk-based-voting reveal-vote u0 u0 nonce nullifier)
   ```

## 🧪 Testing

Run the test suite:
```bash
clarinet test
```

## 🔧 Development

### Requirements
- Clarinet CLI
- Node.js (for commitment generation)
- Basic understanding of commitment schemes

### Local Development
```bash
git clone <repository>
cd ZK-based-Voting
clarinet check
clarinet test
```

## 🛡️ Security Considerations

- ⚠️ **Commitment Generation**: Generate commitments securely off-chain
- ⚠️ **Nullifier Uniqueness**: Ensure nullifiers are truly unique per voter
- ⚠️ **Timing Attacks**: Be aware of block timing for phase transitions  
- ⚠️ **Front-Running**: Commit-reveal prevents front-running during voting

## 📝 Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | ERR_UNAUTHORIZED | Caller lacks permission |
| u101 | ERR_POLL_NOT_FOUND | Poll ID doesn't exist |  
| u102 | ERR_POLL_ENDED | Poll voting period ended |
| u103 | ERR_ALREADY_VOTED | User already voted/revealed |
| u104 | ERR_INVALID_OPTION | Vote option out of range |
| u105 | ERR_POLL_ACTIVE | Poll still active (can't finalize) |
| u106 | ERR_INVALID_COMMITMENT | Commitment verification failed |
| u107 | ERR_REVEAL_PERIOD_ENDED | Too late to reveal |
| u108 | ERR_VOTING_PERIOD_ACTIVE | Still in voting phase |
| u109 | ERR_SELF_DELEGATION | Cannot delegate to yourself |
| u110 | ERR_CIRCULAR_DELEGATION | Circular delegation detected |
| u111 | ERR_DELEGATE_NOT_REGISTERED | Delegate not registered voter |
| u112 | ERR_NO_DELEGATION | No active delegation found |

## 📄 License

This project is open source and available under the MIT License.

## 🤝 Contributing

Contributions welcome! Please read our contributing guidelines and submit pull requests for any improvements.

---

*Built with ❤️ for the Stacks ecosystem*
