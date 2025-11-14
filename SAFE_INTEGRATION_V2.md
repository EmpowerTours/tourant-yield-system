# Safe API Integration - YieldStrategyV2

This guide shows how to integrate the new YieldStrategyV2 contract with Safe transactions.

## Contract Addresses

```bash
YIELD_STRATEGY_V2=0xe1895d0A166cf750E5e8620A63445661C67112d5
TOURS_TOKEN=0xa123600c82E69cB311B0e068B06Bfa9F787699B7
PASSPORT_NFT_V2=0x04a8983587B79cd0a4927AE71040caf3baA613f1
SAFE_ACCOUNT=0x9c751Ba8D48f9Fa49Af0ef0A8227D0189aEd84f5
```

## Key Changes from V1

### V1 (Old - Broken)
```typescript
// This fails with 0x177e802f
await yieldStrategy.stakeWithNFT(
  toursAmount,
  passportId
);
```

### V2 (New - Working!)
```typescript
// Safe stakes on behalf of user - no NFT transfer!
await yieldStrategyV2.stakeWithNFT(
  passportNFTAddress,  // 0x04a8983587B79cd0a4927AE71040caf3baA613f1
  passportId,          // User's passport token ID
  toursAmount,         // Amount to stake
  userAddress          // ← Beneficiary (actual NFT owner)
);
```

## TypeScript/JavaScript Integration

### 1. Contract ABI

```typescript
// YieldStrategyV2 ABI (minimal - just what we need)
const YIELD_STRATEGY_V2_ABI = [
  {
    "inputs": [
      {"internalType": "address", "name": "nftAddress", "type": "address"},
      {"internalType": "uint256", "name": "passportId", "type": "uint256"},
      {"internalType": "uint256", "name": "toursAmount", "type": "uint256"},
      {"internalType": "address", "name": "beneficiary", "type": "address"}
    ],
    "name": "stakeWithNFT",
    "outputs": [],
    "stateMutability": "nonpayable",
    "type": "function"
  },
  {
    "inputs": [
      {"internalType": "address", "name": "nftAddress", "type": "address"},
      {"internalType": "uint256", "name": "passportId", "type": "uint256"}
    ],
    "name": "unstake",
    "outputs": [],
    "stateMutability": "nonpayable",
    "type": "function"
  },
  {
    "inputs": [
      {"internalType": "address", "name": "user", "type": "address"}
    ],
    "name": "getPosition",
    "outputs": [
      {
        "components": [
          {"internalType": "uint256", "name": "monDeposited", "type": "uint256"},
          {"internalType": "uint256", "name": "sharesOwned", "type": "uint256"},
          {"internalType": "uint256", "name": "toursStaked", "type": "uint256"},
          {"internalType": "uint256", "name": "lastDepositTime", "type": "uint256"},
          {"internalType": "uint256", "name": "passportTokenId", "type": "uint256"},
          {"internalType": "address", "name": "beneficiary", "type": "address"}
        ],
        "internalType": "struct EmpowerToursYieldStrategyV2.Position",
        "name": "position",
        "type": "tuple"
      }
    ],
    "stateMutability": "view",
    "type": "function"
  },
  {
    "inputs": [
      {"internalType": "address", "name": "nftAddress", "type": "address"},
      {"internalType": "uint256", "name": "nftTokenId", "type": "uint256"}
    ],
    "name": "nftCollateralUsed",
    "outputs": [
      {"internalType": "bool", "name": "", "type": "bool"}
    ],
    "stateMutability": "view",
    "type": "function"
  }
] as const;

// TOURS Token ABI (for approval)
const TOURS_TOKEN_ABI = [
  {
    "inputs": [
      {"internalType": "address", "name": "spender", "type": "address"},
      {"internalType": "uint256", "name": "amount", "type": "uint256"}
    ],
    "name": "approve",
    "outputs": [
      {"internalType": "bool", "name": "", "type": "bool"}
    ],
    "stateMutability": "nonpayable",
    "type": "function"
  }
] as const;
```

### 2. Viem Integration (Modern)

```typescript
import { createPublicClient, createWalletClient, http, parseEther, encodeFunctionData } from 'viem';
import { monadTestnet } from 'viem/chains'; // You may need to define this chain

// Configure Monad Testnet
const monadTestnetChain = {
  id: 10143,
  name: 'Monad Testnet',
  network: 'monad-testnet',
  nativeCurrency: { name: 'Monad', symbol: 'MON', decimals: 18 },
  rpcUrls: {
    default: { http: ['https://testnet-rpc.monad.xyz'] },
    public: { http: ['https://testnet-rpc.monad.xyz'] },
  },
  blockExplorers: {
    default: { name: 'MonadScan', url: 'https://testnet-explorer.monad.xyz' },
  },
};

// Contract addresses
const YIELD_STRATEGY_V2 = '0xe1895d0A166cf750E5e8620A63445661C67112d5';
const TOURS_TOKEN = '0xa123600c82E69cB311B0e068B06Bfa9F787699B7';
const PASSPORT_NFT_V2 = '0x04a8983587B79cd0a4927AE71040caf3baA613f1';
const SAFE_ACCOUNT = '0x9c751Ba8D48f9Fa49Af0ef0A8227D0189aEd84f5';

// Create client
const publicClient = createPublicClient({
  chain: monadTestnetChain,
  transport: http(),
});

/**
 * Step 1: Check if user owns the Passport NFT
 */
async function checkPassportOwnership(userAddress: string, passportId: bigint): Promise<boolean> {
  try {
    const owner = await publicClient.readContract({
      address: PASSPORT_NFT_V2,
      abi: [{
        inputs: [{ name: "tokenId", type: "uint256" }],
        name: "ownerOf",
        outputs: [{ name: "", type: "address" }],
        stateMutability: "view",
        type: "function"
      }],
      functionName: 'ownerOf',
      args: [passportId],
    });

    return owner.toLowerCase() === userAddress.toLowerCase();
  } catch (error) {
    console.error('Error checking passport ownership:', error);
    return false;
  }
}

/**
 * Step 2: Check if NFT is already used as collateral
 */
async function checkNFTCollateral(passportId: bigint): Promise<boolean> {
  try {
    const isUsed = await publicClient.readContract({
      address: YIELD_STRATEGY_V2,
      abi: YIELD_STRATEGY_V2_ABI,
      functionName: 'nftCollateralUsed',
      args: [PASSPORT_NFT_V2, passportId],
    });

    return isUsed;
  } catch (error) {
    console.error('Error checking NFT collateral:', error);
    return false;
  }
}

/**
 * Step 3: Encode Safe transaction for TOURS approval
 */
function encodeToursApproval(amount: bigint): string {
  return encodeFunctionData({
    abi: TOURS_TOKEN_ABI,
    functionName: 'approve',
    args: [YIELD_STRATEGY_V2, amount],
  });
}

/**
 * Step 4: Encode Safe transaction for stakeWithNFT
 */
function encodeStakeWithNFT(
  passportId: bigint,
  toursAmount: bigint,
  beneficiary: string
): string {
  return encodeFunctionData({
    abi: YIELD_STRATEGY_V2_ABI,
    functionName: 'stakeWithNFT',
    args: [
      PASSPORT_NFT_V2,
      passportId,
      toursAmount,
      beneficiary,
    ],
  });
}

/**
 * Main function: Stake TOURS on behalf of user via Safe
 */
export async function stakeWithSafe(
  userAddress: string,
  passportId: bigint,
  toursAmount: bigint
): Promise<{
  approvalTx: { to: string; value: string; data: string };
  stakeTx: { to: string; value: string; data: string };
}> {
  // Validate ownership
  const ownsPassport = await checkPassportOwnership(userAddress, passportId);
  if (!ownsPassport) {
    throw new Error(`User ${userAddress} does not own Passport NFT #${passportId}`);
  }

  // Check collateral status
  const isCollateral = await checkNFTCollateral(passportId);
  if (isCollateral) {
    throw new Error(`Passport NFT #${passportId} is already used as collateral`);
  }

  // Build transactions
  const approvalTx = {
    to: TOURS_TOKEN,
    value: '0',
    data: encodeToursApproval(toursAmount),
  };

  const stakeTx = {
    to: YIELD_STRATEGY_V2,
    value: '0',
    data: encodeStakeWithNFT(passportId, toursAmount, userAddress),
  };

  return { approvalTx, stakeTx };
}
```

### 3. Safe SDK Integration

```typescript
import Safe, { EthersAdapter } from '@safe-global/protocol-kit';
import { ethers } from 'ethers';

/**
 * Execute Safe transaction with YieldStrategyV2
 */
export async function executeStakingViaSafe(
  userAddress: string,
  passportId: number,
  toursAmount: string // Amount in ether units (e.g., "1000")
) {
  // 1. Setup Safe
  const provider = new ethers.providers.JsonRpcProvider('https://testnet-rpc.monad.xyz');
  const signer = new ethers.Wallet(process.env.SAFE_OWNER_PRIVATE_KEY!, provider);

  const ethAdapter = new EthersAdapter({
    ethers,
    signerOrProvider: signer,
  });

  const safeSdk = await Safe.create({
    ethAdapter,
    safeAddress: SAFE_ACCOUNT,
  });

  // 2. Generate transaction data
  const toursAmountWei = parseEther(toursAmount);
  const { approvalTx, stakeTx } = await stakeWithSafe(
    userAddress,
    BigInt(passportId),
    toursAmountWei
  );

  // 3. Create batch transaction
  const safeTransactions = [
    {
      to: approvalTx.to,
      value: approvalTx.value,
      data: approvalTx.data,
      operation: 0, // CALL
    },
    {
      to: stakeTx.to,
      value: stakeTx.value,
      data: stakeTx.data,
      operation: 0, // CALL
    },
  ];

  // 4. Execute batch
  const safeTransaction = await safeSdk.createTransaction({ safeTransactionData: safeTransactions });
  const executeTxResponse = await safeSdk.executeTransaction(safeTransaction);
  const receipt = await executeTxResponse.transactionResponse?.wait();

  console.log('✅ Staking transaction executed:', receipt?.transactionHash);

  return receipt;
}
```

### 4. API Route Example (Next.js)

```typescript
// app/api/stake/route.ts
import { NextRequest, NextResponse } from 'next/server';
import { parseEther } from 'viem';
import { stakeWithSafe } from '@/lib/safe';

export async function POST(request: NextRequest) {
  try {
    const body = await request.json();
    const { userAddress, passportId, toursAmount } = body;

    // Validate inputs
    if (!userAddress || !passportId || !toursAmount) {
      return NextResponse.json(
        { error: 'Missing required fields: userAddress, passportId, toursAmount' },
        { status: 400 }
      );
    }

    // Execute staking via Safe
    const receipt = await executeStakingViaSafe(
      userAddress,
      parseInt(passportId),
      toursAmount
    );

    return NextResponse.json({
      success: true,
      transactionHash: receipt?.transactionHash,
      message: `Successfully staked ${toursAmount} TOURS for user ${userAddress}`,
    });
  } catch (error: any) {
    console.error('Staking error:', error);
    return NextResponse.json(
      { error: error.message || 'Failed to stake' },
      { status: 500 }
    );
  }
}
```

### 5. Frontend Usage

```typescript
// components/StakeButton.tsx
import { useState } from 'react';

export function StakeButton({
  userAddress,
  passportId,
  toursAmount,
}: {
  userAddress: string;
  passportId: number;
  toursAmount: string;
}) {
  const [loading, setLoading] = useState(false);
  const [txHash, setTxHash] = useState<string | null>(null);

  const handleStake = async () => {
    setLoading(true);
    try {
      const response = await fetch('/api/stake', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          userAddress,
          passportId,
          toursAmount,
        }),
      });

      const data = await response.json();

      if (data.success) {
        setTxHash(data.transactionHash);
        alert(`✅ Staked successfully! TX: ${data.transactionHash}`);
      } else {
        alert(`❌ Error: ${data.error}`);
      }
    } catch (error) {
      console.error('Stake failed:', error);
      alert('❌ Staking failed');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div>
      <button
        onClick={handleStake}
        disabled={loading}
        className="px-4 py-2 bg-blue-600 text-white rounded disabled:opacity-50"
      >
        {loading ? 'Staking...' : `Stake ${toursAmount} TOURS`}
      </button>

      {txHash && (
        <a
          href={`https://testnet-explorer.monad.xyz/tx/${txHash}`}
          target="_blank"
          rel="noopener noreferrer"
          className="text-blue-500 underline mt-2 block"
        >
          View Transaction
        </a>
      )}
    </div>
  );
}
```

## Key Benefits of V2 Integration

✅ **No NFT Approval Needed** - Remove all NFT approval UI/logic
✅ **No NFT Transfer** - User keeps their Passport NFT
✅ **Safe Delegation** - Safe stakes on behalf of users
✅ **Better UX** - Simpler flow, fewer transaction steps
✅ **Same Security** - NFT tracked as collateral without transfer

## Testing

```bash
# Check user's position
cast call $YIELD_STRATEGY_V2 \
  "getPosition(address)" \
  $USER_ADDRESS \
  --rpc-url https://testnet-rpc.monad.xyz

# Check NFT collateral status
cast call $YIELD_STRATEGY_V2 \
  "nftCollateralUsed(address,uint256)" \
  $PASSPORT_NFT_V2 \
  $PASSPORT_ID \
  --rpc-url https://testnet-rpc.monad.xyz
```

## Migration Checklist

- [x] Deploy YieldStrategyV2 to Monad testnet
- [ ] Update environment variables
  - [ ] Add `YIELD_STRATEGY_V2_ADDRESS=0xe1895d0A166cf750E5e8620A63445661C67112d5`
- [ ] Update contract ABIs
  - [ ] Add `stakeWithNFT` with beneficiary parameter
  - [ ] Add `nftCollateralUsed` view function
- [ ] Update Safe transaction encoding
  - [ ] Change from 2 args to 4 args
  - [ ] Add `nftAddress` parameter
  - [ ] Add `beneficiary` parameter
- [ ] Remove NFT approval logic
  - [ ] Remove NFT approval transaction
  - [ ] Remove NFT approval UI
- [ ] Update API routes
  - [ ] Change contract address
  - [ ] Update function parameters
- [ ] Test integration
  - [ ] Test with Safe account
  - [ ] Verify user receives position
  - [ ] Verify NFT stays with user
  - [ ] Check collateral tracking

## Support

For issues or questions, see:
- Contract: `DEPLOY_YIELD_STRATEGY_V2.md`
- Monadscan: https://testnet-explorer.monad.xyz/address/0xe1895d0A166cf750E5e8620A63445661C67112d5
