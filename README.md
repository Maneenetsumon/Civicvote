# 🏛️ CivicVote - Decentralized Civic Governance

A Clarity smart contract enabling transparent and democratic voting on civic projects, budget allocations, and urban initiatives on the Stacks blockchain.

## 🌟 Features

- **👥 Citizen Registration**: Register as a verified citizen to participate in governance
- **📝 Proposal Creation**: Submit civic projects and budget requests
- **🗳️ Democratic Voting**: Vote on proposals with transparent tallying
- **💰 Budget Management**: Track and allocate municipal budgets by category
- **⏰ Time-bound Voting**: Proposals have defined voting periods
- **🔒 Secure Governance**: Only registered citizens can vote and propose

## 🚀 Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing

### Installation

```bash
git clone <your-repo>
cd civicvote
clarinet check
```

## 📋 Usage

### 1. Register as a Citizen
```clarity
(contract-call? .Civicvote register-citizen)
```

### 2. Set Budget (Admin Only)
```clarity
(contract-call? .Civicvote set-total-budget u1000000)
(contract-call? .Civicvote allocate-category-budget "infrastructure" u500000)
```

### 3. Create a Proposal
```clarity
(contract-call? .Civicvote create-proposal 
  "New Park Development" 
  "Build a community park in downtown area with playground and green spaces"
  u50000
  u1000
  "infrastructure")
```

### 4. Vote on Proposals
```clarity
(contract-call? .Civicvote vote-on-proposal u1 true)
```

### 5. Finalize Voting
```clarity
(contract-call? .Civicvote finalize-proposal u1)
```

## 🔍 Read-Only Functions

- `get-proposal`: Get proposal details
- `get-vote`: Check how someone voted
- `is-citizen-registered`: Verify citizen status
- `get-proposal-count`: Total number of proposals
- `get-proposal-results`: Get voting results
- `is-voting-active`: Check if voting is still open

## 📊 Contract Structure

### Data Maps
- **proposals**: Store all civic proposals with voting data
- **votes**: Track individual votes per proposal
- **citizen-registry**: Manage registered citizens
- **budget-allocations**: Track budget by category

### Proposal Statuses
- `active`: Currently accepting votes
- `approved`: Passed and funded
- `rejected`: Failed to get majority
- `rejected-budget`: Approved but insufficient budget
- `emergency-closed`: Closed by admin

## 🛡️ Security Features

- Only registered citizens can vote and propose
- One vote per citizen per proposal
- Time-bound voting periods
- Budget validation before approval
- Emergency closure capability for admins

## 🎯 Use Cases

- **Municipal Budget Voting**: Citizens vote on how tax money is spent
- **Infrastructure Projects**: Propose and vote on new roads, parks, facilities
- **Policy Initiatives**: Democratic decision-making on local policies
- **Community Programs**: Fund local events and social programs

## 🔧 Testing

```bash
clarinet test
```

## 📈 Future Enhancements

- Weighted voting based on stake
- Multi-signature admin controls
- Proposal amendments
- Voting delegation
- Integration with identity verification systems

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests
5. Submit a pull request

## 📄 License

MIT License - see LICENSE file for details

