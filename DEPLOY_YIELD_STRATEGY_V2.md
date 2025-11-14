# Deploy EmpowerToursYieldStrategyV2 - Beneficiary Parameter Fix

## 🎯 Problem This Solves

**Error**: `0x177e802f` - Passport NFT transfer restriction
**Issue**: Safe couldn't transfer Passport NFT to YieldStrategy (even with approval)
**Solution**: V2 adds `beneficiary` parameter - Safe stakes TOURS on behalf of NFT owner

## Quick Deploy

```bash
source .env && forge script script/DeployYieldStrategyV2.s.sol:DeployYieldStrategyV2 \
  --rpc-url $MONAD_RPC \
  --broadcast \
  --verify \
  --etherscan-api-key $MONADSCAN_API_KEY \
  -vvvv
```

## What Changed: V1 vs V2

### V1 (Old - Broken)
```solidity
function stakeWithNFT(uint256 toursAmount, uint256 passportId) external {
    // Problem: Requires msg.sender to own NFT
    // Safe can't transfer NFT due to 0x177e802f error
    toursToken.transferFrom(msg.sender, address(this), toursAmount);
    positions[msg.sender] = ...;
}
```

### V2 (New - Fixed)
```solidity
function stakeWithNFT(
    address nftAddress,
    uint256 passportId,
    uint256 toursAmount,
    address beneficiary  // ← The actual NFT owner
) external {
    // Safe (msg.sender) sends TOURS
    // Beneficiary (NFT owner) gets the position
    // NFT stays with owner - no transfer needed!

    require(IERC721(nftAddress).ownerOf(passportId) == beneficiary, "Not NFT owner");
    toursToken.transferFrom(msg.sender, address(this), toursAmount);
    positions[beneficiary] = ...;
    nftCollateralUsed[nftAddress][passportId] = true;
}
```

## Constructor Parameters

From your `.env`:
- **TOURS_TOKEN_ADDRESS**: `0xa123600c82E69cB311B0e068B06Bfa9F787699B7`
- **NEXT_PUBLIC_DRAGON_ROUTER**: `0x00EA77CfCD29d461250B85D3569D0E235d8Fbd1e`
- **NEXT_PUBLIC_PASSPORT_NFT_V2**: `0x04a8983587B79cd0a4927AE71040caf3baA613f1`

## Flow Diagram

```
User (NFT Owner)                 Safe (BOT_SMART_ACCOUNT)           YieldStrategyV2
     |                                  |                                  |
     | 1. Owns Passport NFT #123        |                                  |
     |--------------------------------->|                                  |
     |                                  |                                  |
     |                                  | 2. Has TOURS tokens              |
     |                                  |--------------------------------->|
     |                                  |                                  |
     |                                  | 3. Calls stakeWithNFT(           |
     |                                  |      nft, #123, 1000 TOURS,      |
     |                                  |      beneficiary=User)           |
     |                                  |--------------------------------->|
     |                                  |                                  |
     |                                  |                   4. Verifies:  |
     |<-------------------------------------------------------------------|
     |                                  |    ownerOf(#123) == User ✓      |
     |                                  |                                  |
     |                                  | 5. Transfer TOURS from Safe     |
     |                                  |--------------------------------->|
     |                                  |                                  |
     | 6. Position created for User     |                   6. Store:     |
     |<-------------------------------------------------------------------|
     |    (not Safe!)                   |    positions[User] = {...}       |
     |                                  |    nftCollateral[#123] = true    |
     |                                  |                                  |
     | 7. User keeps NFT                |                                  |
     | 8. User owns staking position    |                                  |
     | 9. User receives yields          |                                  |
```

## Key Features Added

### 1. Beneficiary Parameter
- Safe sends TOURS (as `msg.sender`)
- Beneficiary gets staking position
- NFT verification against beneficiary, not `msg.sender`

### 2. NFT Collateral Tracking
```solidity
mapping(address => mapping(uint256 => bool)) public nftCollateralUsed;
```
- Prevents duplicate staking with same NFT
- NFT marked as collateral without transfer
- Released on unstake

### 3. Unstake Function
```solidity
function unstake(address nftAddress, uint256 passportId) external {
    // Release NFT collateral
    // Return TOURS to beneficiary
}
```

## API Integration Changes

### Before (V1 - Broken)
```typescript
// This fails with 0x177e802f
const tx = await yieldStrategy.stakeWithNFT(
  toursAmount,
  passportId
);
```

### After (V2 - Fixed)
```typescript
// Safe stakes on behalf of user
const tx = await yieldStrategyV2.stakeWithNFT(
  passportNFTAddress,  // 0x04a8983587B79cd0a4927AE71040caf3baA613f1
  passportId,          // User's passport token ID
  toursAmount,         // Amount to stake
  userAddress          // ← Beneficiary (actual NFT owner)
);
```

### Complete Safe Transaction Flow
```typescript
import { encodeFunctionData } from 'viem';

// 1. Encode stakeWithNFT call
const data = encodeFunctionData({
  abi: yieldStrategyV2ABI,
  functionName: 'stakeWithNFT',
  args: [
    passportNFTAddress,  // 0x04a8983587B79cd0a4927AE71040caf3baA613f1
    passportId,          // e.g., 123
    parseEther('1000'),  // 1000 TOURS
    userAddress          // User's wallet (NFT owner)
  ]
});

// 2. Create Safe transaction
const safeTransaction = {
  to: yieldStrategyV2Address,
  value: '0',
  data: data,
  operation: 0  // CALL
};

// 3. Execute via Safe SDK
await safeSdk.executeTransaction(safeTransaction);
```

## Manual Verification (if needed)

```bash
forge verify-contract <DEPLOYED_ADDRESS> \
  src/core/EmpowerToursYieldStrategyV2.sol:EmpowerToursYieldStrategyV2 \
  --chain-id 10143 \
  --etherscan-api-key $MONADSCAN_API_KEY \
  --constructor-args $(cast abi-encode "constructor(address,address,address)" \
    $TOURS_TOKEN_ADDRESS \
    $NEXT_PUBLIC_DRAGON_ROUTER \
    $NEXT_PUBLIC_PASSPORT_NFT_V2) \
  --watch
```

## Post-Deployment Checklist

- [ ] Contract deployed and verified on Monadscan
- [ ] Update `.env` with new contract address:
  ```bash
  NEXT_PUBLIC_YIELD_STRATEGY_V2=<deployed_address>
  ```
- [ ] Update frontend API calls to use new function signature
- [ ] Remove NFT approval UI (no longer needed!)
- [ ] Test delegation flow:
  - [ ] Safe has TOURS tokens
  - [ ] User owns Passport NFT
  - [ ] Safe calls `stakeWithNFT(nft, id, amount, user)`
  - [ ] User's position created successfully
  - [ ] NFT stays with user
  - [ ] Position shows in user's portfolio

## Testing Commands

### 1. Check Deployment
```bash
cast call <YIELD_STRATEGY_V2> "owner()(address)" --rpc-url $MONAD_RPC
cast call <YIELD_STRATEGY_V2> "toursToken()(address)" --rpc-url $MONAD_RPC
```

### 2. Test Staking (via Safe)
```bash
# First, Safe approves TOURS
cast send $TOURS_TOKEN_ADDRESS \
  "approve(address,uint256)" \
  <YIELD_STRATEGY_V2> \
  1000000000000000000000 \
  --rpc-url $MONAD_RPC \
  --private-key $SAFE_OWNER_PRIVATE_KEY

# Then, Safe stakes on behalf of user
cast send <YIELD_STRATEGY_V2> \
  "stakeWithNFT(address,uint256,uint256,address)" \
  $NEXT_PUBLIC_PASSPORT_NFT_V2 \
  <PASSPORT_ID> \
  1000000000000000000000 \
  <USER_ADDRESS> \
  --rpc-url $MONAD_RPC \
  --private-key $SAFE_OWNER_PRIVATE_KEY
```

### 3. Verify Position
```bash
cast call <YIELD_STRATEGY_V2> \
  "getPosition(address)" \
  <USER_ADDRESS> \
  --rpc-url $MONAD_RPC
```

## Troubleshooting

### Error: "Not NFT owner"
- Make sure `beneficiary` parameter matches actual NFT owner
- Check: `cast call $PASSPORT_NFT "ownerOf(uint256)" <TOKEN_ID>`

### Error: "NFT already used as collateral"
- NFT already has active staking position
- User must unstake first: `yieldStrategy.unstake(nftAddress, tokenId)`

### Error: "Insufficient shares"
- User trying to withdraw more than staked
- Check position: `getPosition(userAddress)`

## Security Considerations

✅ **NFT Ownership Verified**: Checks `beneficiary` owns NFT
✅ **Collateral Tracking**: Prevents double-staking same NFT
✅ **Position Ownership**: Only beneficiary can unstake
✅ **ReentrancyGuard**: All external functions protected
✅ **No NFT Transfer**: NFT stays with owner (safer!)

## Contract Addresses

After deployment, update these addresses:

```bash
# Add to .env
NEXT_PUBLIC_YIELD_STRATEGY_V2=<deployed_address>

# Existing addresses
TOURS_TOKEN_ADDRESS=0xa123600c82E69cB311B0e068B06Bfa9F787699B7
NEXT_PUBLIC_PASSPORT_NFT_V2=0x04a8983587B79cd0a4927AE71040caf3baA613f1
NEXT_PUBLIC_DRAGON_ROUTER=0x00EA77CfCD29d461250B85D3569D0E235d8Fbd1e
BOT_SMART_ACCOUNT_ADDRESS=0x9c751Ba8D48f9Fa49Af0ef0A8227D0189aEd84f5
```

## Summary

🎯 **Problem**: Passport NFT has transfer restrictions (0x177e802f)
✅ **Solution**: YieldStrategyV2 with beneficiary parameter
🚀 **Result**: Safe can stake TOURS on behalf of users without NFT transfer
💡 **Benefit**: Better UX - users keep their Passport NFTs!
