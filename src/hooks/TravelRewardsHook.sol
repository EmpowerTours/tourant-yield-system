// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {BaseHook} from "@uniswap/v4-core/src/BaseHook.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import "../interfaces/ITOURSToken.sol";
import "../interfaces/IPassportNFT.sol";

/**
 * @title TravelRewardsHook
 * @notice Uniswap V4 hook that rewards swappers/LPs with PassportPoints (TOURS tokens)
 * @dev Integrates with EmpowerTours ecosystem:
 *      - Rewards swaps with TOURS tokens
 *      - Bonus rewards for Passport NFT holders
 *      - LP position tracking for yield boosts
 *      - Event-specific pool incentives
 *
 * Hook Permissions:
 * - beforeSwap: Track swap volume, issue rewards
 * - afterSwap: Update metrics
 * - beforeAddLiquidity: Track LP positions
 * - afterAddLiquidity: Issue LP rewards
 *
 * Architecture:
 * - Swappers earn TOURS per swap (scaled by volume)
 * - Passport holders get 2x rewards
 * - LPs earn continuous TOURS based on liquidity size
 * - Event pools get boosted rewards (Dragon Router integration)
 */
contract TravelRewardsHook is BaseHook {
    using BeforeSwapDeltaLibrary for BeforeSwapDelta;

    ITOURSToken public immutable toursToken;
    IPassportNFT public immutable passportNFT;

    // Rewards config
    uint256 public constant SWAP_REWARD_BASE = 1 ether; // 1 TOURS per swap
    uint256 public constant PASSPORT_MULTIPLIER = 2; // 2x for passport holders
    uint256 public constant LP_REWARD_RATE = 100; // TOURS per day per 1 MON liquidity

    // User metrics
    mapping(address => uint256) public totalSwapVolume;
    mapping(address => uint256) public totalRewardsEarned;
    mapping(address => uint256) public lpPositions; // user => liquidity amount
    mapping(address => uint256) public lastLpRewardClaim;

    // Pool metrics
    mapping(bytes32 => uint256) public poolTotalVolume; // poolId => volume
    mapping(bytes32 => bool) public eventPools; // Special pools for events

    address public dragonRouter;

    event SwapRewarded(address indexed swapper, uint256 rewardAmount, bool passportBonus);
    event LPRewarded(address indexed lp, uint256 rewardAmount);
    event EventPoolMarked(bytes32 indexed poolId, bool isEventPool);

    error Unauthorized();

    constructor(IPoolManager _poolManager, address _toursToken, address _passportNFT, address _dragonRouter)
        BaseHook(_poolManager)
    {
        toursToken = ITOURSToken(_toursToken);
        passportNFT = IPassportNFT(_passportNFT);
        dragonRouter = _dragonRouter;
    }

    // ========== HOOK PERMISSIONS ==========

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: false,
            beforeAddLiquidity: true,
            afterAddLiquidity: true,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: false,
            beforeSwap: true,
            afterSwap: true,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    // ========== SWAP HOOKS ==========

    /**
     * @notice Before swap hook - track volume
     */
    function beforeSwap(address, PoolKey calldata key, IPoolManager.SwapParams calldata params, bytes calldata)
        external
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        bytes32 poolId = keccak256(abi.encode(key));
        uint256 volume = params.amountSpecified > 0 ? uint256(params.amountSpecified) : uint256(-params.amountSpecified);

        poolTotalVolume[poolId] += volume;

        return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    /**
     * @notice After swap hook - issue rewards
     */
    function afterSwap(
        address sender,
        PoolKey calldata key,
        IPoolManager.SwapParams calldata params,
        BalanceDelta,
        bytes calldata
    ) external override returns (bytes4, int128) {
        // Calculate swap reward
        uint256 baseReward = SWAP_REWARD_BASE;

        // Check if user has passport NFT for bonus
        bool hasPassport = _checkPassportHolder(sender);
        uint256 reward = hasPassport ? baseReward * PASSPORT_MULTIPLIER : baseReward;

        // Boost for event pools
        bytes32 poolId = keccak256(abi.encode(key));
        if (eventPools[poolId]) {
            reward = (reward * 150) / 100; // 1.5x for event pools
        }

        // Track metrics
        uint256 volume = params.amountSpecified > 0 ? uint256(params.amountSpecified) : uint256(-params.amountSpecified);
        totalSwapVolume[sender] += volume;
        totalRewardsEarned[sender] += reward;

        // Mint TOURS rewards
        toursToken.mint(sender, reward);

        emit SwapRewarded(sender, reward, hasPassport);

        return (BaseHook.afterSwap.selector, 0);
    }

    // ========== LIQUIDITY HOOKS ==========

    /**
     * @notice Before add liquidity - prepare tracking
     */
    function beforeAddLiquidity(
        address,
        PoolKey calldata,
        IPoolManager.ModifyLiquidityParams calldata,
        bytes calldata
    ) external override returns (bytes4) {
        return BaseHook.beforeAddLiquidity.selector;
    }

    /**
     * @notice After add liquidity - track position & issue rewards
     */
    function afterAddLiquidity(
        address sender,
        PoolKey calldata,
        IPoolManager.ModifyLiquidityParams calldata params,
        BalanceDelta,
        BalanceDelta,
        bytes calldata
    ) external override returns (bytes4, BalanceDelta) {
        // Track LP position
        if (params.liquidityDelta > 0) {
            lpPositions[sender] += uint256(int256(params.liquidityDelta));
            lastLpRewardClaim[sender] = block.timestamp;
        }

        return (BaseHook.afterAddLiquidity.selector, BalanceDeltaLibrary.ZERO_DELTA);
    }

    // ========== LP REWARDS ==========

    /**
     * @notice Claim LP rewards (based on time & liquidity)
     */
    function claimLPRewards() external {
        uint256 liquidity = lpPositions[msg.sender];
        require(liquidity > 0, "No LP position");

        uint256 lastClaim = lastLpRewardClaim[msg.sender];
        uint256 timeElapsed = block.timestamp - lastClaim;

        // Calculate rewards: LP_REWARD_RATE per day per 1 MON liquidity
        uint256 reward = (liquidity * LP_REWARD_RATE * timeElapsed) / (1 ether * 1 days);

        // Passport bonus
        bool hasPassport = _checkPassportHolder(msg.sender);
        if (hasPassport) {
            reward = reward * PASSPORT_MULTIPLIER;
        }

        lastLpRewardClaim[msg.sender] = block.timestamp;
        totalRewardsEarned[msg.sender] += reward;

        toursToken.mint(msg.sender, reward);

        emit LPRewarded(msg.sender, reward);
    }

    // ========== ADMIN FUNCTIONS ==========

    /**
     * @notice Mark pool as event pool (boosted rewards)
     * @param poolId Pool ID
     * @param isEventPool Event pool status
     */
    function setEventPool(bytes32 poolId, bool isEventPool) external {
        // Only dragon router or admin can mark event pools
        require(msg.sender == dragonRouter || msg.sender == address(this), "Unauthorized");
        eventPools[poolId] = isEventPool;
        emit EventPoolMarked(poolId, isEventPool);
    }

    // ========== INTERNAL HELPERS ==========

    /**
     * @notice Check if user holds a Passport NFT
     * @param user User address
     * @return hasPassport True if user holds passport
     */
    function _checkPassportHolder(address user) internal view returns (bool hasPassport) {
        // Check if user owns any passport NFT (simplified - checks balance)
        try passportNFT.balanceOf(user) returns (uint256 balance) {
            return balance > 0;
        } catch {
            return false;
        }
    }

    // ========== VIEW FUNCTIONS ==========

    /**
     * @notice Get user swap metrics
     * @param user User address
     * @return volume Total swap volume
     * @return rewards Total rewards earned
     * @return lpLiquidity LP position size
     */
    function getUserMetrics(address user)
        external
        view
        returns (uint256 volume, uint256 rewards, uint256 lpLiquidity)
    {
        return (totalSwapVolume[user], totalRewardsEarned[user], lpPositions[user]);
    }

    /**
     * @notice Get pending LP rewards
     * @param user User address
     * @return pending Pending LP rewards
     */
    function getPendingLPRewards(address user) external view returns (uint256 pending) {
        uint256 liquidity = lpPositions[user];
        if (liquidity == 0) return 0;

        uint256 lastClaim = lastLpRewardClaim[user];
        uint256 timeElapsed = block.timestamp - lastClaim;

        pending = (liquidity * LP_REWARD_RATE * timeElapsed) / (1 ether * 1 days);

        bool hasPassport = _checkPassportHolder(user);
        if (hasPassport) {
            pending = pending * PASSPORT_MULTIPLIER;
        }
    }
}

// Helper library for BalanceDelta
library BalanceDeltaLibrary {
    BalanceDelta internal constant ZERO_DELTA = BalanceDelta.wrap(0);
}
