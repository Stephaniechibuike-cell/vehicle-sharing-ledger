# Vehicle Sharing Ledger

A decentralized vehicle sharing platform built on the Stacks blockchain using Clarity smart contracts. This system enables peer-to-peer car and bike sharing with on-chain rental agreements, automated time tracking, tokenized usage fees, mileage-based charges, and dispute mediation.

## Overview

The Vehicle Sharing Ledger provides a trustless infrastructure for vehicle sharing operations. Vehicle owners can list their cars and bikes for rent, while renters can book vehicles with transparent pricing and automated payment settlements. All rental sessions, payments, and dispute resolutions are recorded immutably on-chain.

## Features

### Core Functionality
- **Vehicle Registration**: Owners can register vehicles with detailed specifications and pricing
- **Booking System**: Renters can reserve vehicles for specific time periods
- **Automated Payments**: Token-based payment system with automatic settlements
- **Time Tracking**: On-chain tracking of rental duration and timestamps
- **Mileage Fees**: Distance-based pricing with odometer recording
- **Penalty System**: Automated late return penalties and damage deposits
- **Dispute Mediation**: On-chain dispute handling with admin oversight

### Technical Features
- Secure booking lifecycle management (pending → active → completed)
- Owner-controlled vehicle availability
- Deposit requirements with automatic refunds
- Late fee calculations based on rental duration
- Mileage-based fee structure
- Emergency termination capabilities
- Comprehensive event logging

## Smart Contracts

### rental-core.clar
The main contract handling all rental operations including:
- Vehicle registration and management
- Booking creation and lifecycle
- Payment processing and settlements
- Fee calculations (time-based and mileage-based)
- Penalty enforcement
- Dispute resolution

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm (for testing)
- Stacks wallet for deployment

### Installation

1. Clone the repository:
```bash
git clone https://github.com/Patrikudo-bit/vehicle-sharing-ledger.git
cd vehicle-sharing-ledger
```

2. Install dependencies:
```bash
npm install
```

3. Check contract syntax:
```bash
clarinet check
```

4. Run tests:
```bash
npm test
```

## Usage

### Registering a Vehicle
Owners can register vehicles by calling `register-vehicle` with vehicle details, hourly rate, and mileage rate.

### Booking a Vehicle
Renters call `create-booking` with vehicle ID and rental hours, along with required deposit.

### Starting a Rental
Owner confirms rental start with `start-rental`, recording initial odometer reading.

### Ending a Rental
Rental concludes with `complete-rental`, calculating final fees based on time and mileage.

### Handling Disputes
Either party can raise disputes via `raise-dispute`, with admin mediation available.

## Contract Architecture

```
rental-core.clar
├── Data Variables
│   ├── contract-owner
│   ├── next-vehicle-id
│   └── next-booking-id
├── Data Maps
│   ├── vehicles
│   ├── bookings
│   └── disputes
└── Public Functions
    ├── register-vehicle
    ├── create-booking
    ├── start-rental
    ├── complete-rental
    ├── cancel-booking
    ├── raise-dispute
    └── resolve-dispute
```

## Security Considerations

- All payments are handled through STX token transfers
- Deposit system protects owners from damages and late returns
- Only authorized parties can modify bookings
- Admin functions restricted to contract owner
- Comprehensive input validation on all public functions

## Development

### Running Local Tests
```bash
clarinet test
```

### Deploying to Testnet
```bash
clarinet deploy --testnet
```

## License

MIT License

## Contributing

Contributions are welcome! Please open an issue or submit a pull request.

## Contact

For questions and support, please open an issue on GitHub.
