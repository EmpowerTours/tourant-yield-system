# Tourant Yield System

> **Monad-native yield engine for EmpowerTours**: Octant-inspired strategies with Uniswap V4 hooks for directional event funding.

Tourant (Tours + Octant) is a DeFi primitive that powers **emergent, market-driven travel experiences** through passive yield generation. Built on Monad testnet with [Kintsu StakedMonadV2](https://docs.kintsu.xyz/developers/staking) liquid staking and Uniswap V4 hooks.

---

## 🌐 Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                     EmpowerTours Ecosystem                   │
│                    (Farcaster Mini App + Privy)              │
└────────────────────┬────────────────────────────────────────┘
                     │
         ┌───────────▼──────────┐
         │   PassportNFT v2     │  ← User identity (mint @ 0.01 ETH)
         │   - Venue stamps     │  ← Record event attendance
         │   - Staking proxy    │  ← Stake TOURS for yields
         │   - Credit scoring   │  ← Based on stamps + yields
         └───────────┬──────────┘
                     │
         ┌───────────▼──────────────────────┐
         │  EmpowerToursYieldStrategy       │
         │  - Deposits MON to Kintsu        │  ← 0xe1d2439b75fb9746e7Bc6cB777Ae10AA7f7ef9c5
         │  - Earns ~4% APY from staking    │
         │  - Harvests & compounds rewards  │
         └───────────┬──────────────────────┘
                     │ (Yield routing)
         ┌───────────▼──────────────────────┐
         │      DragonRouter                │  ← Directional allocation
         │  - 40% → Event pools             │
         │  - 30% → Venue incentives        │
         │  - 20% → Public goods            │
         │  - 10% → Treasury                │
         └───────────┬──────────────────────┘
                     │
    ┌────────────────┼────────────────┐
    │                │                │
┌───▼────┐   ┌──────▼──────┐   ┌────▼─────┐
│ Events │   │   Venues    │   │ Treasury │
│ Funding│   │ Incentives  │   │   Fees   │
└────────┘   └─────────────┘   └──────────┘
```

### 🔗 Uniswap V4 Integration

```
┌──────────────────────────────────────┐
│     Uniswap V4 PoolManager          │
│     (Monad Deployment)              │
└────────────┬─────────────────────────┘
             │
  ┌──────────▼────────────────┐
  │  TravelRewardsHook        │  ← Reward swaps/LPs with TOURS
  │  - beforeSwap: Track vol  │
  │  - afterSwap: Issue TOURS │  (1 TOURS/swap, 2x for Passport holders)
  │  - afterAddLiquidity: LP  │  (100 TOURS/day per 1 MON LP)
  │  - Event pool bonuses     │  (1.5x for event-specific pools)
  └───────────────────────────┘
```

---

## 🏗️ Core Contracts

### 1. **TOURSToken** (`src/core/TOURSToken.sol`)

ERC20 governance/utility token for the EmpowerTours ecosystem.

- **Total Supply**: 1 billion TOURS (100M initial mint)
- **Minting**: Authorized minters (YieldStrategy, TravelRewardsHook)
- **Burning**: Open burn for deflationary mechanics

**Key Functions:**
- `mint(address to, uint256 amount)` - Mint TOURS (authorized only)
- `burn(uint256 amount)` - Burn TOURS from sender
- `addMinter(address minter)` - Authorize minter (admin)

---

### 2. **PassportNFT v2** (`src/core/PassportNFT.sol`)

User identity NFT with travel stamps, staking, and credit scoring.

**Features:**
- **Minting**: 0.01 ETH to mint passport
- **Stamps**: Record event attendance (venue, artist, location, eventId)
- **Staking**: Stake TOURS via YieldStrategy proxy
- **Portfolio**: `getPortfolioValue()` = staked TOURS + estimated yields
- **Credit Score**: `getCreditScore()` = f(stamps, stake, yield) → 0-1000

**Key Functions:**
- `mint()` - Mint passport @ 0.01 ETH
- `addStamp(tokenId, venue, artist, location, eventId)` - Add venue stamp (authorized)
- `stakeTours(tokenId, amount)` - Stake TOURS with passport
- `getPortfolioValue(tokenId)` - Get estimated portfolio value
- `getCreditScore(tokenId)` - Get credit score (0-1000)

**Credit Score Formula:**
- Stamps: 2 points/stamp (max 400)
- Staking: 1 point per 10 TOURS staked (max 300)
- Yield: 1 point per 1 MON yield earned (max 300)

---

### 3. **EmpowerToursYieldStrategy** (`src/core/EmpowerToursYieldStrategy.sol`)

Yield generation via Kintsu StakedMonadV2 liquid staking.

**Production Contract**: `0xe1d2439b75fb9746e7Bc6cB777Ae10AA7f7ef9c5` (Kintsu on Monad testnet)

**Flow:**
1. Users deposit MON → Strategy deposits to Kintsu for sMON shares
2. Kintsu stakes MON → Earns ~4% APY from Monad PoS
3. Harvest compounds rewards → Routes net yield to DragonRouter
4. Performance fee: 10% (1000 BPS)

**Key Functions:**
- `deposit()` - Deposit MON, receive sMON shares
- `stakeWithNFT(toursAmount, passportId)` - Stake TOURS with passport
- `requestWithdraw(sharesAmount)` - Request unlock (starts cooldown)
- `redeem(batchId)` - Redeem MON after cooldown
- `harvest()` - Compound rewards, route to DragonRouter
- `getPortfolioValue()` - Get total strategy value

---

### 4. **DragonRouter** (`src/core/DragonRouter.sol`)

Directional yield allocation (Octant-inspired, no votes).

**Default Weights:**
- 40% → Event pools (manifested events)
- 30% → Venue incentives (popular venues)
- 20% → Public goods (community initiatives)
- 10% → Treasury (protocol sustainability)

**Emergent Dynamics:**
- Yields flow to events/venues based on participation
- No voting: Market-driven allocation via stamps/attendance
- Event contracts claim allocated funds
- Venue addresses claim incentives

**Key Functions:**
- `receive()` - Accept yield from YieldStrategy, allocate to pools
- `allocateToEvent(eventId, amount)` - Allocate to specific event
- `claimEventFunds(eventId, recipient)` - Claim event allocation
- `claimVenueIncentive(amount)` - Claim venue incentive
- `setAllocationWeights(...)` - Update allocation weights (admin)

---

### 5. **TravelRewardsHook** (`src/hooks/TravelRewardsHook.sol`)

Uniswap V4 hook rewarding swappers/LPs with TOURS.

**Hook Permissions:**
- `beforeSwap` - Track swap volume
- `afterSwap` - Issue TOURS rewards
- `beforeAddLiquidity` - Track LP positions
- `afterAddLiquidity` - Issue LP rewards

**Rewards:**
- **Swaps**: 1 TOURS/swap (2x for Passport holders, 1.5x for event pools)
- **LPs**: 100 TOURS/day per 1 MON liquidity (2x for Passport holders)

**Key Functions:**
- `afterSwap(...)` - Issue swap rewards (hook callback)
- `afterAddLiquidity(...)` - Track LP position (hook callback)
- `claimLPRewards()` - Claim accumulated LP rewards
- `setEventPool(poolId, isEventPool)` - Mark pool for boosted rewards
- `getUserMetrics(user)` - Get swap volume, rewards, LP position
- `getPendingLPRewards(user)` - Get pending LP rewards

---

## 🚀 Deployment

### Prerequisites

1. **Install Foundry:**
   ```bash
   curl -L https://foundry.paradigm.xyz | bash
   foundryup
   ```

2. **Get Monad Testnet MON:**
   - Faucet: [https://faucet.monad.xyz](https://faucet.monad.xyz)
   - Request testnet MON for deployment & testing

3. **Set up `.env`:**
   ```bash
   cp .env.example .env
   # Edit .env with your private key and config
   ```

### Deploy Core Contracts

```bash
# Compile contracts
forge build

# Run tests (optional)
forge test

# Deploy to Monad testnet
forge script script/Deploy.s.sol:Deploy \
  --rpc-url monad_testnet \
  --broadcast \
  --verify \
  -vvvv
```

**Deployed Contracts:**
- TOURSToken
- DragonRouter
- EmpowerToursYieldStrategy
- PassportNFT

### Deploy TravelRewardsHook (requires Uniswap V4 PoolManager)

```bash
# Set environment variables
export POOL_MANAGER_ADDRESS=<uniswap_v4_pool_manager>
export TOURS_TOKEN_ADDRESS=<tours_token_from_deploy>
export PASSPORT_NFT_ADDRESS=<passport_nft_from_deploy>
export DRAGON_ROUTER_ADDRESS=<dragon_router_from_deploy>

# Deploy hook
forge script script/DeployHook.s.sol:DeployHook \
  --rpc-url monad_testnet \
  --broadcast \
  --verify \
  -vvvv
```

**Post-deployment:**
```bash
# Add hook as TOURS minter
cast send <TOURS_TOKEN_ADDRESS> \
  "addMinter(address)" \
  <TRAVEL_REWARDS_HOOK_ADDRESS> \
  --rpc-url monad_testnet \
  --private-key $PRIVATE_KEY
```

---

## 🧪 Testing

### Unit Tests

```bash
# Run all tests
forge test

# Run specific test
forge test --match-contract PassportNFTTest

# Run with verbosity
forge test -vvv

# Run with gas reports
forge test --gas-report
```

### Integration Flow

1. **Mint Passport:**
   ```bash
   cast send <PASSPORT_NFT_ADDRESS> \
     "mint()" \
     --value 0.01ether \
     --rpc-url monad_testnet \
     --private-key $PRIVATE_KEY
   ```

2. **Deposit to Strategy:**
   ```bash
   cast send <YIELD_STRATEGY_ADDRESS> \
     "deposit()" \
     --value 1ether \
     --rpc-url monad_testnet \
     --private-key $PRIVATE_KEY
   ```

3. **Stake TOURS:**
   ```bash
   # Approve TOURS
   cast send <TOURS_TOKEN_ADDRESS> \
     "approve(address,uint256)" \
     <PASSPORT_NFT_ADDRESS> \
     100000000000000000000 \
     --rpc-url monad_testnet \
     --private-key $PRIVATE_KEY

   # Stake with passport
   cast send <PASSPORT_NFT_ADDRESS> \
     "stakeTours(uint256,uint256)" \
     1 \
     100000000000000000000 \
     --rpc-url monad_testnet \
     --private-key $PRIVATE_KEY
   ```

4. **Check Portfolio:**
   ```bash
   cast call <PASSPORT_NFT_ADDRESS> \
     "getPortfolioValue(uint256)" \
     1 \
     --rpc-url monad_testnet
   ```

5. **Harvest Yields:**
   ```bash
   cast send <YIELD_STRATEGY_ADDRESS> \
     "harvest()" \
     --rpc-url monad_testnet \
     --private-key $PRIVATE_KEY
   ```

---

## 📊 Key Metrics

### Strategy Performance
- **APY**: ~4% (from Kintsu liquid staking)
- **Performance Fee**: 10%
- **Harvest Cooldown**: 1 day
- **Min Deposit**: 0.01 MON

### Passport Economics
- **Mint Price**: 0.01 ETH
- **Credit Score Max**: 1000
- **Staking Multiplier**: 2x for Passport holders

### Hook Rewards
- **Swap Reward**: 1 TOURS/swap
- **Passport Bonus**: 2x rewards
- **Event Pool Bonus**: 1.5x rewards
- **LP Reward**: 100 TOURS/day per 1 MON LP

---

## 🔐 Security Considerations

### Production Readiness
- ✅ Kintsu StakedMonadV2: Production contract on Monad testnet
- ✅ OpenZeppelin contracts: Industry-standard security
- ✅ ReentrancyGuard: All external calls protected
- ✅ Access control: Ownable + role-based permissions
- ⚠️ **Audit Required**: Before mainnet deployment

### Known Limitations
1. **Cooldown Handling**: Simplified batchId tracking (use Kintsu's actual batch system in production)
2. **Oracle Integration**: Assumes 4% APY for portfolio estimates (integrate Kintsu's rate oracle)
3. **Slippage Protection**: Add min output checks for Kintsu deposits/redeems
4. **Emergency Pause**: Implement pausable mechanisms for circuit breaker

---

## 🛣️ Roadmap

### Phase 1: MVP (Current)
- [x] Core contracts (TOURS, Passport, Strategy, Router)
- [x] Kintsu integration (StakedMonadV2)
- [x] Uniswap V4 hook (TravelRewardsHook)
- [x] Deployment scripts
- [ ] Testnet deployment & testing

### Phase 2: Integration
- [ ] Event contract integration (stamp authorization)
- [ ] Tanda contract integration (group coordination)
- [ ] Farcaster mini app connection (Privy wallet)
- [ ] MonadScan verification

### Phase 3: Production
- [ ] Security audit (Tier 1 firm)
- [ ] Mainnet deployment
- [ ] Oracle integration (Kintsu rate feeds)
- [ ] DAO governance (TOURS token voting)

### Phase 4: Expansion
- [ ] Multi-chain support (Optimism, Base)
- [ ] Yearn V3 vault integration
- [ ] Aave V3 lending markets
- [ ] Cross-chain yield aggregation

---

## 🤝 Contributing

We welcome contributions! Please see [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines.

### Development Setup

```bash
# Clone repo with submodules
git clone --recursive https://github.com/EmpowerTours/tourant-yield-system

# Install dependencies
forge install

# Run tests
forge test

# Format code
forge fmt
```

---

## 📚 Resources

### EmpowerTours
- **Main App**: [empowertours.xyz](https://empowertours.xyz)
- **Farcaster**: [@empowertours](https://warpcast.com/empowertours)
- **GitHub**: [github.com/EmpowerTours](https://github.com/EmpowerTours)

### Monad
- **Docs**: [docs.monad.xyz](https://docs.monad.xyz)
- **Testnet Faucet**: [faucet.monad.xyz](https://faucet.monad.xyz)
- **Explorer**: [testnet-explorer.monad.xyz](https://testnet-explorer.monad.xyz)

### Kintsu
- **Docs**: [docs.kintsu.xyz](https://docs.kintsu.xyz)
- **StakedMonadV2**: `0xe1d2439b75fb9746e7Bc6cB777Ae10AA7f7ef9c5`

### Uniswap V4
- **Docs**: [docs.uniswap.org/contracts/v4](https://docs.uniswap.org/contracts/v4)
- **Hooks**: [github.com/Uniswap/v4-core](https://github.com/Uniswap/v4-core)

---

## 📄 License

This project is licensed under the **MIT License** - see [LICENSE](LICENSE) file for details.

---

## 🙏 Acknowledgments

- **Octant**: Inspiration for passive, market-driven yield allocation
- **Yearn Finance**: V3 strategy architecture patterns
- **Kintsu**: Liquid staking infrastructure on Monad
- **Uniswap**: V4 hooks for composable DeFi primitives
- **OpenZeppelin**: Battle-tested smart contract libraries

---

**Built with 🚀 by the EmpowerTours team**

*Emergent, market-driven travel experiences powered by DeFi yields.*
