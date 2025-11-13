// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/**
 * @title IKintsuStakedMonad
 * @notice Interface for Kintsu's StakedMonadV2 contract on Monad testnet
 * @dev Production contract: 0xe1d2439b75fb9746e7Bc6cB777Ae10AA7f7ef9c5
 * Documentation: https://docs.kintsu.xyz/developers/staking
 */
interface IKintsuStakedMonad {
    /**
     * @notice Deposit MON to receive sMON shares
     * @return shares Amount of sMON shares minted
     */
    function deposit() external payable returns (uint256 shares);

    /**
     * @notice Request unlock of sMON shares (starts cooldown)
     * @param shares Amount of sMON shares to burn
     * @return spotValue Amount of MON redeemable after cooldown
     */
    function requestUnlock(uint256 shares) external returns (uint256 spotValue);

    /**
     * @notice Redeem unlocked MON after cooldown period
     * @param batchId Batch ID from requestUnlock
     * @return amount Amount of MON redeemed
     */
    function redeem(uint256 batchId) external returns (uint256 amount);

    /**
     * @notice Compound staking rewards
     */
    function compound() external;

    /**
     * @notice Get exchange rate of sMON to MON
     * @return rate Exchange rate (1 sMON = rate MON)
     */
    function exchangeRate() external view returns (uint256 rate);

    /**
     * @notice Get total staked MON
     * @return totalStaked Total MON staked
     */
    function totalStaked() external view returns (uint256 totalStaked);

    /**
     * @notice Get user's sMON balance
     * @param account User address
     * @return balance sMON balance
     */
    function balanceOf(address account) external view returns (uint256 balance);

    /**
     * @notice Get pending unlock info for user
     * @param account User address
     * @param batchId Batch ID
     * @return unlockAmount Amount unlocking
     * @return unlockTime Timestamp when unlock completes
     */
    function getPendingUnlock(address account, uint256 batchId)
        external
        view
        returns (uint256 unlockAmount, uint256 unlockTime);
}
