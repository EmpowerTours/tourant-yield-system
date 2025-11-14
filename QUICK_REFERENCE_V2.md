# YieldStrategyV2 Quick Reference

## Contract Address
```
YieldStrategyV2: 0xe1895d0A166cf750E5e8620A63445661C67112d5
```

## Key Change

### Before (V1)
```solidity
function stakeWithNFT(uint256 toursAmount, uint256 passportId)
```

### After (V2)
```solidity
function stakeWithNFT(
    address nftAddress,      // PassportNFT address
    uint256 passportId,      // User's passport token ID
    uint256 toursAmount,     // Amount to stake
    address beneficiary      // ← User address (NFT owner)
)
```

## Safe API Call (Viem)

```typescript
import { encodeFunctionData, parseEther } from 'viem';

// 1. Approve TOURS
const approveData = encodeFunctionData({
  abi: [{
    name: 'approve',
    type: 'function',
    inputs: [
      { name: 'spender', type: 'address' },
      { name: 'amount', type: 'uint256' }
    ],
  }],
  functionName: 'approve',
  args: ['0xe1895d0A166cf750E5e8620A63445661C67112d5', parseEther('1000')],
});

// 2. Stake with NFT
const stakeData = encodeFunctionData({
  abi: [{
    name: 'stakeWithNFT',
    type: 'function',
    inputs: [
      { name: 'nftAddress', type: 'address' },
      { name: 'passportId', type: 'uint256' },
      { name: 'toursAmount', type: 'uint256' },
      { name: 'beneficiary', type: 'address' }
    ],
  }],
  functionName: 'stakeWithNFT',
  args: [
    '0x04a8983587B79cd0a4927AE71040caf3baA613f1', // PassportNFT
    BigInt(passportId),
    parseEther('1000'),
    userAddress, // ← Beneficiary
  ],
});

// 3. Execute via Safe
const safeTransactions = [
  {
    to: '0xa123600c82E69cB311B0e068B06Bfa9F787699B7', // TOURS token
    value: '0',
    data: approveData,
  },
  {
    to: '0xe1895d0A166cf750E5e8620A63445661C67112d5', // YieldStrategyV2
    value: '0',
    data: stakeData,
  },
];
```

## Environment Variables

```bash
# Add to your .env
YIELD_STRATEGY_V2_ADDRESS=0xe1895d0A166cf750E5e8620A63445661C67112d5
TOURS_TOKEN_ADDRESS=0xa123600c82E69cB311B0e068B06Bfa9F787699B7
PASSPORT_NFT_V2_ADDRESS=0x04a8983587B79cd0a4927AE71040caf3baA613f1
SAFE_ACCOUNT_ADDRESS=0x9c751Ba8D48f9Fa49Af0ef0A8227D0189aEd84f5
```

## Test Command

```bash
# Stake via Safe (using cast)
cast send $YIELD_STRATEGY_V2_ADDRESS \
  "stakeWithNFT(address,uint256,uint256,address)" \
  $PASSPORT_NFT_V2_ADDRESS \
  123 \
  1000000000000000000000 \
  $USER_ADDRESS \
  --rpc-url https://testnet-rpc.monad.xyz \
  --private-key $SAFE_OWNER_PRIVATE_KEY
```

## What Changed

| Aspect | V1 | V2 |
|--------|----|----|
| NFT Transfer | Required ❌ | Not required ✅ |
| NFT Approval | Required ❌ | Not required ✅ |
| Parameters | 2 | 4 |
| Position Owner | `msg.sender` (Safe) | `beneficiary` (User) |
| Error | 0x177e802f | Fixed ✅ |

## Full Integration Guide

See `SAFE_INTEGRATION_V2.md` for complete TypeScript/JavaScript examples.
