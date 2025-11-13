// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "../interfaces/ITOURSToken.sol";
import "../interfaces/IPassportNFT.sol";

/**
 * @title PassportNFT
 * @notice EmpowerTours Passport NFT v2 - Travel identity with staking, stamps, and credit scoring
 * @dev Upgrades from v1:
 *      - Venue stamps (record event visits with location/artist data)
 *      - Staking integration (stake TOURS via YieldStrategy)
 *      - Portfolio value tracking (stakes + stamps + estimated yields)
 *      - Credit score (based on activity, stamps, yield participation)
 *
 * Architecture:
 * - Users mint passport at 0.01 ETH
 * - Accumulate stamps by attending events (called by event contracts)
 * - Stake TOURS to earn yields via strategy
 * - Portfolio value = staked TOURS + estimated yield earnings
 * - Credit score = f(stamps, stake duration, yield participation)
 */
contract PassportNFT is ERC721, ERC721URIStorage, Ownable, ReentrancyGuard, IPassportNFT {
    ITOURSToken public immutable toursToken;
    address public yieldStrategy;

    uint256 private _tokenIdCounter;
    uint256 public constant MINT_PRICE = 0.01 ether;

    // Passport stamps
    mapping(uint256 => Stamp[]) private _stamps;

    // Passport metadata
    mapping(uint256 => uint256) public stakedTours; // tokenId => TOURS staked
    mapping(uint256 => uint256) public stakeTimestamp; // tokenId => when staked
    mapping(uint256 => uint256) public totalYieldEarned; // tokenId => cumulative yield

    // Authorized stampers (event contracts, Tanda contracts)
    mapping(address => bool) public authorizedStampers;

    // Base URI for metadata
    string private _baseTokenURI;

    event PassportMinted(address indexed owner, uint256 indexed tokenId);
    event StampAdded(uint256 indexed tokenId, string venue, string artist, uint256 eventId);
    event ToursStaked(uint256 indexed tokenId, uint256 amount);
    event ToursUnstaked(uint256 indexed tokenId, uint256 amount);
    event YieldClaimed(uint256 indexed tokenId, uint256 amount);
    event StamperAuthorized(address indexed stamper, bool authorized);

    error InsufficientPayment();
    error Unauthorized();
    error ZeroAddress();
    error InvalidTokenId();

    constructor(address _toursToken, address _yieldStrategy, string memory baseURI)
        ERC721("EmpowerTours Passport", "EMPOWER")
        Ownable(msg.sender)
    {
        if (_toursToken == address(0) || _yieldStrategy == address(0)) revert ZeroAddress();
        toursToken = ITOURSToken(_toursToken);
        yieldStrategy = _yieldStrategy;
        _baseTokenURI = baseURI;
    }

    // ========== MINTING ==========

    /**
     * @notice Mint a new passport NFT
     * @return tokenId ID of minted passport
     */
    function mint() external payable nonReentrant returns (uint256 tokenId) {
        if (msg.value < MINT_PRICE) revert InsufficientPayment();

        tokenId = ++_tokenIdCounter;
        _safeMint(msg.sender, tokenId);

        emit PassportMinted(msg.sender, tokenId);

        // Refund excess
        if (msg.value > MINT_PRICE) {
            payable(msg.sender).transfer(msg.value - MINT_PRICE);
        }
    }

    // ========== STAMPS ==========

    /**
     * @notice Add a venue stamp to passport (called by authorized event contracts)
     * @param tokenId Passport token ID
     * @param venue Venue name
     * @param artist Artist name
     * @param location Location
     * @param eventId Associated event ID
     */
    function addStamp(
        uint256 tokenId,
        string calldata venue,
        string calldata artist,
        string calldata location,
        uint256 eventId
    ) external {
        if (!authorizedStampers[msg.sender]) revert Unauthorized();
        if (!_ownerOf(tokenId) != address(0)) revert InvalidTokenId();

        _stamps[tokenId].push(
            Stamp({venue: venue, artist: artist, location: location, timestamp: block.timestamp, eventId: eventId})
        );

        emit StampAdded(tokenId, venue, artist, eventId);
    }

    /**
     * @notice Get passport stamps
     * @param tokenId Passport token ID
     * @return stamps Array of stamps
     */
    function getStamps(uint256 tokenId) external view returns (Stamp[] memory stamps) {
        if (!_ownerOf(tokenId) != address(0)) revert InvalidTokenId();
        return _stamps[tokenId];
    }

    /**
     * @notice Get stamp count
     * @param tokenId Passport token ID
     * @return count Number of stamps
     */
    function getStampCount(uint256 tokenId) external view returns (uint256 count) {
        return _stamps[tokenId].length;
    }

    // ========== STAKING ==========

    /**
     * @notice Stake TOURS with passport (proxies to YieldStrategy)
     * @param tokenId Passport token ID
     * @param amount TOURS amount to stake
     */
    function stakeTours(uint256 tokenId, uint256 amount) external nonReentrant {
        if (ownerOf(tokenId) != msg.sender) revert Unauthorized();
        if (amount == 0) revert("Zero amount");

        // Transfer TOURS from user to strategy
        toursToken.transferFrom(msg.sender, yieldStrategy, amount);

        // Update passport state
        if (stakedTours[tokenId] == 0) {
            stakeTimestamp[tokenId] = block.timestamp;
        }
        stakedTours[tokenId] += amount;

        // Call strategy to stake with NFT
        (bool success,) = yieldStrategy.call(
            abi.encodeWithSignature("stakeWithNFT(uint256,uint256)", amount, tokenId)
        );
        require(success, "Strategy stake failed");

        emit ToursStaked(tokenId, amount);
    }

    /**
     * @notice Unstake TOURS from passport
     * @param tokenId Passport token ID
     * @param amount TOURS amount to unstake
     */
    function unstakeTours(uint256 tokenId, uint256 amount) external nonReentrant {
        if (ownerOf(tokenId) != msg.sender) revert Unauthorized();
        if (amount > stakedTours[tokenId]) revert("Insufficient stake");

        stakedTours[tokenId] -= amount;

        // Transfer from strategy back to user (simplified - assumes liquid unstake)
        toursToken.transferFrom(yieldStrategy, msg.sender, amount);

        emit ToursUnstaked(tokenId, amount);
    }

    // ========== PORTFOLIO & CREDIT SCORE ==========

    /**
     * @notice Get portfolio value for passport
     * @param tokenId Passport token ID
     * @return value Estimated portfolio value in MON
     * @dev Portfolio = staked TOURS + estimated yield earnings
     *      Assumes 4% APY on staked TOURS for yield estimation
     */
    function getPortfolioValue(uint256 tokenId) external view returns (uint256 value) {
        if (!_ownerOf(tokenId) != address(0)) revert InvalidTokenId();

        uint256 staked = stakedTours[tokenId];
        if (staked == 0) return 0;

        // Estimate yield: 4% APY pro-rated by time staked
        uint256 timeStaked = block.timestamp - stakeTimestamp[tokenId];
        uint256 estimatedYield = (staked * 4 * timeStaked) / (100 * 365 days);

        value = staked + estimatedYield + totalYieldEarned[tokenId];
    }

    /**
     * @notice Get credit score based on activity
     * @param tokenId Passport token ID
     * @return score Credit score (0-1000)
     * @dev Score components:
     *      - Stamps: 2 points per stamp (max 400)
     *      - Staking: 1 point per 10 TOURS staked (max 300)
     *      - Yield participation: 1 point per 1 MON yield earned (max 300)
     */
    function getCreditScore(uint256 tokenId) external view returns (uint256 score) {
        if (!_ownerOf(tokenId) != address(0)) revert InvalidTokenId();

        // Stamps component (2 points each, max 400)
        uint256 stampScore = _stamps[tokenId].length * 2;
        if (stampScore > 400) stampScore = 400;

        // Staking component (1 point per 10 TOURS, max 300)
        uint256 stakeScore = stakedTours[tokenId] / (10 ether);
        if (stakeScore > 300) stakeScore = 300;

        // Yield component (1 point per 1 MON, max 300)
        uint256 yieldScore = totalYieldEarned[tokenId] / 1 ether;
        if (yieldScore > 300) yieldScore = 300;

        score = stampScore + stakeScore + yieldScore;
        if (score > 1000) score = 1000;
    }

    // ========== ADMIN FUNCTIONS ==========

    /**
     * @notice Authorize event/Tanda contract to add stamps
     * @param stamper Address to authorize
     * @param authorized Authorization status
     */
    function setAuthorizedStamper(address stamper, bool authorized) external onlyOwner {
        authorizedStampers[stamper] = authorized;
        emit StamperAuthorized(stamper, authorized);
    }

    /**
     * @notice Update yield strategy address
     * @param _yieldStrategy New strategy address
     */
    function setYieldStrategy(address _yieldStrategy) external onlyOwner {
        if (_yieldStrategy == address(0)) revert ZeroAddress();
        yieldStrategy = _yieldStrategy;
    }

    /**
     * @notice Set base URI for metadata
     * @param baseURI New base URI
     */
    function setBaseURI(string memory baseURI) external onlyOwner {
        _baseTokenURI = baseURI;
    }

    /**
     * @notice Withdraw collected mint fees
     */
    function withdraw() external onlyOwner {
        payable(owner()).transfer(address(this).balance);
    }

    // ========== OVERRIDES ==========

    function _baseURI() internal view override returns (string memory) {
        return _baseTokenURI;
    }

    function tokenURI(uint256 tokenId) public view override(ERC721, ERC721URIStorage) returns (string memory) {
        return super.tokenURI(tokenId);
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721, ERC721URIStorage)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}
