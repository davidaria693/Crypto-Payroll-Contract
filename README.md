# 💰 Crypto Payroll Contract

A comprehensive smart contract for managing employee payroll with automated STX payments and deduction management on the Stacks blockchain.

## 🌟 Features

- 👥 **Employee Management**: Add, deactivate, and manage employee records
- 💸 **Automated Payments**: Schedule regular salary payments based on block height
- 🧮 **Deduction System**: Support for multiple deduction types (taxes, insurance, etc.)
- 📊 **Payment History**: Track all payment transactions and deductions
- 🔐 **Admin Controls**: Owner-only access for sensitive operations
- 💼 **Company Balance**: Track and manage company funds

## 🚀 Quick Start

### Prerequisites
- [Clarinet](https://docs.hiro.so/stacks/clarinet) installed
- STX tokens for contract deployment and funding

### Deployment
```bash
clarinet check
clarinet deploy
```

## 📋 Usage Guide

### 1. Initialize Company 🏢
```clarity
(contract-call? .crypto-payroll-contract initialize-company "My Company")
```

### 2. Deposit Funds 💳
```clarity
(contract-call? .crypto-payroll-contract deposit-funds u1000000)
```

### 3. Add Employee 👤
```clarity
(contract-call? .crypto-payroll-contract add-employee 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM 
  "John Doe" 
  u500000 
  u144)
```
- `salary`: Amount in microSTX
- `payment-frequency`: Blocks between payments (144 ≈ 1 day)

### 4. Create Deduction Types 📉
```clarity
(contract-call? .crypto-payroll-contract add-deduction-type "Tax" u2000)
(contract-call? .crypto-payroll-contract add-deduction-type "Insurance" u500)
```
- `percentage`: Basis points (2000 = 20%, 500 = 5%)

### 5. Assign Deductions to Employee 🔗
```clarity
(contract-call? .crypto-payroll-contract assign-deduction u1 u1)
(contract-call? .crypto-payroll-contract assign-deduction u1 u2)
```

### 6. Process Payroll 💰
```clarity
(contract-call? .crypto-payroll-contract process-payroll u1)
```

## 🔍 Query Functions

### Employee Information
```clarity
(contract-call? .crypto-payroll-contract get-employee u1)
(contract-call? .crypto-payroll-contract get-employee-by-wallet 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Payment Status
```clarity
(contract-call? .crypto-payroll-contract is-payment-due u1)
(contract-call? .crypto-payroll-contract calculate-net-salary u1)
(contract-call? .crypto-payroll-contract get-next-payment-block u1)
```

### Company Status
```clarity
(contract-call? .crypto-payroll-contract get-company-balance)
(contract-call? .crypto-payroll-contract get-company-name)
```

### Payment History
```clarity
(contract-call? .crypto-payroll-contract get-payment-history u1 u1)
```

## 📊 Contract Structure

### Core Maps
- **employees**: Employee records with salary and payment info
- **employee-by-wallet**: Wallet to employee ID mapping
- **deduction-types**: Available deduction categories
- **employee-deductions**: Employee-specific deduction amounts
- **payment-history**: Complete payment transaction log

### Key Variables
- **company-balance**: Available funds for payroll
- **next-employee-id**: Auto-incrementing employee counter
- **company-name**: Organization identifier

## ⚡ Payment Frequency Examples

| Frequency | Blocks | Approximate Time |
|-----------|--------|------------------|
| u144      | 144    | ~1 day           |
| u1008     | 1008   | ~1 week          |
| u4320     | 4320   | ~1 month         |

## 🛡️ Security Features

- ✅ Owner-only administrative functions
- ✅ Balance validation before payments
- ✅ Active employee verification
- ✅ Payment timing enforcement
- ✅ Deduction amount validation

## 🔧 Error Codes

| Code | Description |
|------|-------------|
| u100 | Owner only access |
| u101 | Record not found |
| u102 | Already exists |
| u103 | Insufficient funds |
| u104 | Invalid amount |
| u105 | Payment not due |
| u106 | Unauthorized access |
| u107 | Invalid deduction |

## 📝 Example Workflow

1. **Setup**: Initialize company and deposit funds
2. **Onboarding**: Add employees with salaries and payment schedules
3. **Configuration**: Create deduction types and assign to employees
4. **Operations**: Process payroll when payments are due
5. **Monitoring**: Query payment status and history

## 🧪 Testing

```bash
npm install
npm test
```

## 📄 License

MIT License - see LICENSE file for details.

---

Built with ❤️ on Stacks blockchain
