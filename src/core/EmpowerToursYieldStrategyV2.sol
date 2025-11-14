// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "../interfaces/IKintsuStakedMonad.sol";
import "../interfaces/ITOURSToken.sol";

/**
 * @title EmpowerToursYieldStrategyV2
 * @notice Yield strategy with beneficiary parameter - enables delegated staking via Safe
 * @dev V2 upgrades:
 *      - stakeWithNFT accepts beneficiary parameter
 *      - Safe can stake TOURS on behalf of NFT owner (beneficiary)
 *      - NFT stays with owner, no transfer needed
 *      - Fixes 0x177e802f error (Passport NFT transfer restriction)
 *
 * Architecture:
 * - Safe (msg.sender) transfers TOURS tokens
 * - Beneficiary (NFT owner) gets the staking position and yields
 * - NFT remains as collateral without transfer
 * - Kintsu integration for liquid staking yields (~4% APY)
 */
contract EmpowerToursYieldStrategyV2 is Ownable, ReentrancyGuard {
    // Kintsu StakedMonadV2 on Monad testnet
    IKintsuStakedMonad public constant KINTSU =
        IKintsuStakedMonad(0xe1d2439b75fb9746e7Bc6cB777Ae10AA7f7ef9c5);

    ITOURSToken public immutable toursToken;
    address public dragonRouter;
    address public passportNFT;

    // Strategy state
    uint256 public totalDeposited;
    uint256 public totalShares; // sMON shares held
    uint256 public lastHarvest;
    uint256 public totalYieldGenerated;

    // User positions
    struct Position {
        uint256 monDeposited;
        uint256 sharesOwned;
        uint256 toursStaked;
        uint256 lastDepositTime;
        uint256 passportTokenId; // Associated passport NFT
        address beneficiary; // Owner of the position (NFT holder)
    }

    mapping(address => Position) public positions;
    mapping(uint256 => uint256) public pendingUnlocks; // batchId => amount

    // NFT collateral tracking
    mapping(address => mapping(uint256 => bool)) public nftCollateralUsed;

    // Constants
    uint256 public constant HARVEST_COOLDOWN = 1 days;
    uint256 public constant MIN_DEPOSIT = 0.01 ether; // 0.01 MON minimum
    uint256 public constant PERFORMANCE_FEE_BPS = 1000; // 10% performance fee

    event Deposited(address indexed user, uint256 amount, uint256 shares);
    event Withdrawn(address indexed user, uint256 amount, uint256 batchId);
    event Redeemed(address indexed user, uint256 amount, uint256 batchId);
    event Harvested(uint256 yield, uint256 fee, uint256 routed);
    event DirectionalAllocation(address indexed router, uint256 amount);
    event PassportStaked(
        address indexed staker,
        address indexed beneficiary,
        uint256 passportId,
        uint256 toursAmount,
        address nftAddress
    );

    error InsufficientDeposit();
    error HarvestCooldown();
    error Unauthorized();
    error ZeroAddress();
    error NFTAlreadyUsed();
    error NotNFTOwner();

    constructor(address _toursToken, address _dragonRouter, address _passportNFT) Ownable(msg.sender) {
        if (_toursToken == address(0) || _dragonRouter == address(0) || _passportNFT == address(0)) {
            revert ZeroAddress();
        }
        toursToken = ITOURSToken(_toursToken);
        dragonRouter = _dragonRouter;
        passportNFT = _passportNFT;
        lastHarvest = block.timestamp;
    }

    // ========== USER FUNCTIONS ==========

    /**
     * @notice Deposit MON to strategy (receives sMON from Kintsu)
     * @return shares sMON shares received
     */
    function deposit() external payable nonReentrant returns (uint256 shares) {
        if (msg.value < MIN_DEPOSIT) revert InsufficientDeposit();

        // Deploy funds to Kintsu
        shares = _deployFunds(msg.value);

        // Update user position
        Position storage pos = positions[msg.sender];
        pos.monDeposited += msg.value;
        pos.sharesOwned += shares;
        pos.lastDepositTime = block.timestamp;
        pos.beneficiary = msg.sender;

        totalDeposited += msg.value;
        totalShares += shares;

        emit Deposited(msg.sender, msg.value, shares);
    }

    /**
     * @notice Stake TOURS with passport NFT - V2 with beneficiary parameter
     * @dev Enables Safe to stake on behalf of NFT owner (beneficiary)
     * @param nftAddress Address of the NFT contract (PassportNFT)
     * @param passportId Associated passport NFT ID
     * @param toursAmount Amount of TOURS to stake
     * @param beneficiary The actual NFT owner who will receive the position
     */
    function stakeWithNFT(
        address nftAddress,
        uint256 passportId,
        uint256 toursAmount,
        address beneficiary
    ) external nonReentrant {
        // Verify beneficiary owns the NFT (not msg.sender)
        if (IERC721(nftAddress).ownerOf(passportId) != beneficiary) revert NotNFTOwner();

        // Verify NFT not already used as collateral
        if (nftCollateralUsed[nftAddress][passportId]) revert NFTAlreadyUsed();

        // Transfer TOURS from staker (msg.sender = Safe)
        toursToken.transferFrom(msg.sender, address(this), toursAmount);

        // Update position for beneficiary (NFT owner)
        Position storage pos = positions[beneficiary];
        pos.toursStaked += toursAmount;
        pos.passportTokenId = passportId;
        pos.beneficiary = beneficiary;
        pos.lastDepositTime = block.timestamp;

        // Mark NFT as collateral
        nftCollateralUsed[nftAddress][passportId] = true;

        emit PassportStaked(msg.sender, beneficiary, passportId, toursAmount, nftAddress);
    }

    /**
     * @notice Request withdrawal (initiates Kintsu unlock cooldown)
     * @param sharesAmount Amount of sMON shares to unlock
     * @return batchId Batch ID for redemption
     */
    function requestWithdraw(uint256 sharesAmount) external nonReentrant returns (uint256 batchId) {
        Position storage pos = positions[msg.sender];
        require(pos.sharesOwned >= sharesAmount, "Insufficient shares");

        // Request unlock from Kintsu
        uint256 spotValue = _freeFunds(sharesAmount);

        pos.sharesOwned -= sharesAmount;
        totalShares -= sharesAmount;

        // Track pending unlock (simplified: use timestamp as batchId)
        batchId = block.timestamp;
        pendingUnlocks[batchId] = spotValue;

        emit Withdrawn(msg.sender, spotValue, batchId);
    }

    /**
     * @notice Redeem unlocked MON after cooldown
     * @param batchId Batch ID from requestWithdraw
     */
    function redeem(uint256 batchId) external nonReentrant {
        uint256 amount = pendingUnlocks[batchId];
        require(amount > 0, "No pending unlock");

        // Redeem from Kintsu (assumes cooldown passed)
        uint256 redeemed = KINTSU.redeem(batchId);
        require(redeemed > 0, "Redemption failed");

        delete pendingUnlocks[batchId];

        // Send MON to user
        payable(msg.sender).transfer(redeemed);

        emit Redeemed(msg.sender, redeemed, batchId);
    }

    /**
     * @notice Unstake position and release NFT collateral
     * @param passportId Passport NFT ID to unstake
     * @param nftAddress NFT contract address
     */
    function unstake(address nftAddress, uint256 passportId) external nonReentrant {
        Position storage pos = positions[msg.sender];
        require(pos.beneficiary == msg.sender, "Not position owner");
        require(pos.passportTokenId == passportId, "Wrong passport ID");

        uint256 toursAmount = pos.toursStaked;
        require(toursAmount > 0, "No staked TOURS");

        // Release NFT collateral
        nftCollateralUsed[nftAddress][passportId] = false;

        // Reset position
        pos.toursStaked = 0;
        pos.passportTokenId = 0;

        // Return TOURS to beneficiary
        toursToken.transfer(msg.sender, toursAmount);
    }

    // ========== STRATEGY MANAGEMENT ==========

    /**
     * @notice Harvest yields and route to DragonRouter
     * @dev Compounds Kintsu rewards, calculates performance fee, routes to directional allocation
     */
    function harvest() external nonReentrant {
        if (block.timestamp < lastHarvest + HARVEST_COOLDOWN) revert HarvestCooldown();

        uint256 beforeBalance = address(this).balance;

        // Compound Kintsu rewards
        KINTSU.compound();

        // Calculate yield generated (simplified: check sMON exchange rate increase)
        uint256 currentValue = _estimatePortfolioValue();
        uint256 yield = currentValue > totalDeposited ? currentValue - totalDeposited : 0;

        if (yield > 0) {
            // Performance fee
            uint256 fee = (yield * PERFORMANCE_FEE_BPS) / 10000;
            uint256 netYield = yield - fee;

            // Route to DragonRouter for directional allocation
            _routeYield(netYield);

            totalYieldGenerated += yield;
            lastHarvest = block.timestamp;

            emit Harvested(yield, fee, netYield);
        }
    }

    /**
     * @notice Get estimated portfolio value in MON
     * @return value Total value in MON
     */
    function getPortfolioValue(address user) external view returns (uint256 value) {
        Position memory pos = positions[user];
        if (pos.sharesOwned == 0) return 0;

        // Get sMON exchange rate
        uint256 rate = KINTSU.exchangeRate();
        value = (pos.sharesOwned * rate) / 1 ether;
    }

    /**
     * @notice Get user position details
     * @param user User address
     * @return position User's position
     */
    function getPosition(address user) external view returns (Position memory position) {
        return positions[user];
    }

    // ========== INTERNAL FUNCTIONS ==========

    /**
     * @notice Deploy funds to Kintsu
     * @param amount MON amount to deposit
     * @return shares sMON shares received
     */
    function _deployFunds(uint256 amount) internal returns (uint256 shares) {
        shares = KINTSU.deposit{value: amount}();
        require(shares > 0, "Deposit failed");
    }

    /**
     * @notice Free funds from Kintsu (request unlock)
     * @param shares sMON shares to unlock
     * @return spotValue MON value unlocking
     */
    function _freeFunds(uint256 shares) internal returns (uint256 spotValue) {
        spotValue = KINTSU.requestUnlock(shares);
        require(spotValue > 0, "Unlock failed");
    }

    /**
     * @notice Route yield to DragonRouter for directional allocation
     * @param amount MON amount to route
     */
    function _routeYield(uint256 amount) internal {
        // Transfer to DragonRouter for event/venue funding
        payable(dragonRouter).transfer(amount);
        emit DirectionalAllocation(dragonRouter, amount);
    }

    /**
     * @notice Estimate portfolio value based on sMON holdings
     * @return value Estimated value in MON
     */
    function _estimatePortfolioValue() internal view returns (uint256 value) {
        if (totalShares == 0) return 0;

        // Get sMON exchange rate
        uint256 rate = KINTSU.exchangeRate();
        value = (totalShares * rate) / 1 ether;
    }

    // ========== ADMIN FUNCTIONS ==========

    /**
     * @notice Update DragonRouter address
     * @param _dragonRouter New router address
     */
    function setDragonRouter(address _dragonRouter) external onlyOwner {
        if (_dragonRouter == address(0)) revert ZeroAddress();
        dragonRouter = _dragonRouter;
    }

    /**
     * @notice Emergency withdraw (admin only)
     * @param to Recipient address
     * @param amount Amount to withdraw
     */
    function emergencyWithdraw(address to, uint256 amount) external onlyOwner {
        payable(to).transfer(amount);
    }

    // Receive MON
    receive() external payable {}
}
