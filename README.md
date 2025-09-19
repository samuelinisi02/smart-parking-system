# Smart Parking System

A blockchain-powered parking space reservation and payment system built on the Stacks blockchain using Clarity smart contracts.

## 🚗 Overview

The Smart Parking System is a decentralized application (dApp) that revolutionizes urban parking management by leveraging blockchain technology. The system allows parking space owners to register their spaces and users to reserve and pay for parking slots in a trustless, transparent manner.

## ✨ Features

### Core Functionality
- **Decentralized Parking Registry**: Register and manage parking spaces on-chain
- **Smart Reservations**: Reserve parking slots with automatic conflict resolution
- **Blockchain Payments**: Secure, transparent payment processing using STX tokens
- **Real-time Availability**: Track parking space availability in real-time
- **Automated Refunds**: Smart contract-based refund system for cancellations

### Key Benefits
- **Transparency**: All transactions and reservations recorded on blockchain
- **Security**: Cryptographic security ensuring tamper-proof records
- **Efficiency**: Automated processes reduce manual intervention
- **Cost-Effective**: Lower fees compared to traditional parking systems
- **Global Access**: Accessible from anywhere with internet connection

## 🏗 Architecture

The system consists of two main smart contracts:

### 1. Parking Slot Registry Contract (`parking-slot-registry.clar`)
- **Purpose**: Manages parking space registration and metadata
- **Key Functions**:
  - Register new parking spaces
  - Update parking space details
  - Track ownership and permissions
  - Manage pricing and availability windows
  - Handle parking space verification

### 2. Payment Contract (`payment-contract.clar`)
- **Purpose**: Handles reservations, payments, and financial transactions
- **Key Functions**:
  - Process parking reservations
  - Handle STX token payments
  - Manage escrow for pending transactions
  - Process refunds and cancellations
  - Track payment history

## 🚀 Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) - Stacks development tool
- [Node.js](https://nodejs.org/) v16 or higher
- [Git](https://git-scm.com/)

### Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/your-username/smart-parking-system.git
   cd smart-parking-system
   ```

2. **Install dependencies**
   ```bash
   npm install
   ```

3. **Verify contracts**
   ```bash
   clarinet check
   ```

4. **Run tests**
   ```bash
   clarinet test
   ```

## 📖 Usage

### For Parking Space Owners

1. **Register Your Parking Space**
   ```clarity
   (contract-call? .parking-slot-registry register-parking-space
     "123 Main St, Slot A1"
     u50000000  ;; 0.5 STX per hour
     u8         ;; Available 8 hours per day
     u30        ;; Available 30 days per month
   )
   ```

2. **Update Space Details**
   ```clarity
   (contract-call? .parking-slot-registry update-parking-space
     u1         ;; Space ID
     u40000000  ;; New price: 0.4 STX per hour
     true       ;; Available
   )
   ```

### For Parking Users

1. **Make a Reservation**
   ```clarity
   (contract-call? .payment-contract make-reservation
     u1         ;; Space ID
     u1634567890  ;; Start timestamp
     u2         ;; Duration in hours
   )
   ```

2. **Cancel Reservation**
   ```clarity
   (contract-call? .payment-contract cancel-reservation u1)
   ```

## 🔧 Development

### Project Structure
```
smart-parking-system/
├── contracts/
│   ├── parking-slot-registry.clar
│   └── payment-contract.clar
├── tests/
│   ├── parking-slot-registry_test.ts
│   └── payment-contract_test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
├── package.json
└── README.md
```

### Testing
The project includes comprehensive test suites for both contracts:

```bash
# Run all tests
clarinet test

# Run specific contract tests
clarinet test --filter parking-slot-registry
clarinet test --filter payment-contract
```

### Deployment

1. **Testnet Deployment**
   ```bash
   clarinet deployments generate --testnet
   clarinet deployments apply --testnet
   ```

2. **Mainnet Deployment**
   ```bash
   clarinet deployments generate --mainnet
   clarinet deployments apply --mainnet
   ```

## 🔐 Security Considerations

- **Access Control**: Function-level permissions ensure only authorized users can perform specific actions
- **Input Validation**: All inputs are validated to prevent invalid states
- **Overflow Protection**: Safe arithmetic operations prevent integer overflow/underflow
- **Reentrancy Protection**: State changes occur before external calls
- **Emergency Stops**: Admin functions for pausing contracts in emergencies

## 💰 Economics

### Fee Structure
- **Registration Fee**: 0.1 STX per parking space registration
- **Transaction Fee**: 0.01 STX per reservation
- **Cancellation Fee**: 10% of reservation amount (within 1 hour of start time)

### Revenue Distribution
- **90%**: Goes to parking space owner
- **8%**: Platform maintenance fee
- **2%**: Developer fund

## 🤝 Contributing

We welcome contributions! Please follow these steps:

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

### Development Guidelines
- Follow Clarity coding standards
- Write comprehensive tests
- Update documentation
- Ensure all tests pass before submitting

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🆘 Support

- **Documentation**: [Stacks Documentation](https://docs.stacks.co/)
- **Community**: [Stacks Discord](https://discord.gg/zrvWsQC)
- **Issues**: [GitHub Issues](https://github.com/your-username/smart-parking-system/issues)

## 🗺 Roadmap

### Phase 1 - Core Features ✅
- Basic parking space registration
- Simple reservation system
- Payment processing

### Phase 2 - Enhanced Features (In Progress)
- Mobile app integration
- Dynamic pricing algorithms
- Multi-token support

### Phase 3 - Advanced Features (Planned)
- IoT sensor integration
- Machine learning for demand prediction
- Cross-chain compatibility

## 📊 Statistics

- **Total Parking Spaces**: Track registered spaces
- **Daily Transactions**: Monitor system usage
- **User Adoption**: Track active users
- **Revenue**: Monitor platform earnings

---

**Built with ❤️ on the Stacks blockchain**

For more information about Stacks and Clarity, visit [stacks.co](https://www.stacks.co/)