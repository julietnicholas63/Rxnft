# 💊 RxNFT - Prescription NFT Tokens

## 🎯 Overview

RxNFT is a tamper-proof prescription management system built on the Stacks blockchain using Clarity smart contracts. Each prescription is represented as a unique NFT token, ensuring authenticity, preventing fraud, and enabling secure digital prescription management.

## ✨ Features

- 🔐 **Tamper-proof prescriptions** - Each prescription is a unique NFT
- 👨‍⚕️ **Doctor authorization** - Only authorized doctors can issue prescriptions  
- 🏥 **Pharmacy verification** - Only authorized pharmacies can fill prescriptions
- 🔄 **Refill management** - Track remaining refills automatically
- ⏰ **Expiration handling** - Automatic expiration date validation
- 📋 **Complete audit trail** - Full prescription history on-chain

## 🚀 Getting Started

### Prerequisites

- Clarinet CLI installed
- Stacks wallet for testing

### Installation

```bash
git clone <repository-url>
cd rxnft
clarinet check
```

## 📖 Usage

### For Contract Owner

**Add authorized doctor:**
```clarity
(contract-call? .Rxnft add-authorized-doctor 'SP1234...)
```

**Add authorized pharmacy:**
```clarity
(contract-call? .Rxnft add-authorized-pharmacy 'SP5678...)
```

### For Doctors

**Issue a prescription:**
```clarity
(contract-call? .Rxnft issue-prescription 
  'SP-PATIENT-ADDRESS
  "Amoxicillin 500mg"
  "Take twice daily"
  u30
  u2
  u1000)
```

### For Pharmacies

**Fill a prescription:**
```clarity
(contract-call? .Rxnft fill-prescription u1)
```

**Process a refill:**
```clarity
(contract-call? .Rxnft refill-prescription u1)
```

### For Patients

**Transfer prescription:**
```clarity
(contract-call? .Rxnft transfer-prescription u1 tx-sender 'SP-NEW-OWNER)
```

## 🔍 Read-Only Functions

- `get-prescription-data` - Get full prescription details
- `get-prescription-owner` - Get current prescription owner
- `is-prescription-valid` - Check if prescription is valid and unfilled
- `can-refill` - Check if prescription can be refilled
- `get-prescription-status` - Get current status (active/filled/expired)

## 🛡️ Security Features

- Only authorized doctors can issue prescriptions
- Only authorized pharmacies can fill prescriptions
- Prescriptions automatically expire based on issue date
- Tamper-proof medication details stored on blockchain
- Complete audit trail for regulatory compliance

## 📊 Error Codes

- `u100` - Owner only operation
- `u101` - Not token owner
- `u102` - Token not found
- `u103` - Not authorized
- `u104` - Already filled
- `u105` - Prescription expired
- `u106` - Invalid refills

## 🧪 Testing

```bash
clarinet test
```

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## 📄 License

This project is licensed under the MIT License.
```

