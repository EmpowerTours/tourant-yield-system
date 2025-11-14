# Deploy PassportNFTv2 to Monad Testnet

## Quick Start

Run this command from your local environment to deploy and verify PassportNFTv2:

```bash
source .env && forge script script/DeployPassportNFTv2.s.sol:DeployPassportNFTv2 \
  --rpc-url $MONAD_RPC \
  --broadcast \
  --verify \
  --etherscan-api-key $MONADSCAN_API_KEY \
  -vvvv
```

## What This Deploys

**PassportNFTv2** - EmpowerTours Passport NFT with:
- Country-based passport minting (0.01 ETH)
- Venue stamps (location, event type, artist, verified status)
- Staking integration with YieldStrategy
- Portfolio value tracking
- Credit score calculation
- Passport-based staking positions

## Constructor Parameters

The deployment script will use these values from your `.env`:

- **TOURS_TOKEN_ADDRESS**: `0xa123600c82E69cB311B0e068B06Bfa9F787699B7`
- **YIELD_STRATEGY_ADDRESS**: `0x8D3d70a5F4eeaE446A70F6f38aBd2adf7c667866`

## Manual Verification (if auto-verify fails)

If the automatic verification fails, you can manually verify with:

```bash
forge verify-contract <DEPLOYED_ADDRESS> \
  src/core/PassportNFTv2.sol:PassportNFTv2 \
  --chain-id 10143 \
  --etherscan-api-key $MONADSCAN_API_KEY \
  --constructor-args $(cast abi-encode "constructor(address,address)" $TOURS_TOKEN_ADDRESS $YIELD_STRATEGY_ADDRESS) \
  --watch
```

## Post-Deployment Steps

1. **Update your .env file** with the new contract address:
   ```bash
   NEXT_PUBLIC_PASSPORT_NFT_V2=<deployed_address>
   ```

2. **Test minting a passport**:
   ```bash
   cast send <PASSPORT_NFT_ADDRESS> \
     "mint(address,string,string,string,string,string)" \
     <YOUR_ADDRESS> \
     "US" \
     "United States" \
     "North America" \
     "Americas" \
     "https://api.empowertours.xyz/metadata/1" \
     --value 0.01ether \
     --rpc-url $MONAD_RPC \
     --private-key $PRIVATE_KEY
   ```

3. **Verify the deployment on Monadscan**:
   - Go to: https://testnet-explorer.monad.xyz/address/<DEPLOYED_ADDRESS>
   - Check the contract is verified
   - Test the read functions

## Contract Features

### Minting
- Users can mint country-specific passports
- 0.01 ETH mint price
- Each user can only have one passport per country code

### Stamps
- Owner, YieldStrategy, or token owner can add venue stamps
- Stamps include: location, event type, artist, timestamp, verified status
- Stamps contribute to credit score

### Staking
- Passport holders can stake TOURS tokens through the passport
- Staking creates positions in the YieldStrategy
- Tracks staked amount per passport

### Portfolio & Credit Score
- Portfolio value = base yield value + stamp boost (up to 100%)
- Credit score = 100 + staked TOURS + stamp bonuses + verified bonuses

## Troubleshooting

### Build Errors
```bash
# Clean and rebuild
forge clean && forge build
```

### RPC Issues
```bash
# Test RPC connection
cast block-number --rpc-url $MONAD_RPC
```

### Gas Estimation Errors
```bash
# Add --legacy flag if gas estimation fails
forge script ... --legacy
```

## Next Steps: Deploy YieldStrategy with Beneficiary

After deploying PassportNFTv2, you'll need to deploy a new YieldStrategy contract with the `beneficiary` parameter to enable Safe-based staking on behalf of users.

See `DEPLOY_YIELD_STRATEGY_BENEFICIARY.md` for instructions (coming next).
