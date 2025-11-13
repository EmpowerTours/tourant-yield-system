// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title DragonRouter
 * @notice Directional yield allocation router for EmpowerTours
 * @dev Routes yield from YieldStrategy to:
 *      1. Event pools (manifested events get funding)
 *      2. Venue incentives (popular venues get rewards)
 *      3. Public goods (community initiatives)
 *      4. Treasury (protocol sustainability)
 *
 * Octant-inspired: Passive, market-driven allocation
 * - No votes: yields flow based on event participation & venue activity
 * - Emergent dynamics: Popular events/venues attract more yields
 * - Directional: Users influence by attending (stamps) & staking
 *
 * Architecture:
 * - YieldStrategy sends harvested yields here
 * - Router allocates based on configurable weights
 * - Event contracts claim allocated funds
 * - Venue incentives distributed to authorized venues
 */
contract DragonRouter is Ownable, ReentrancyGuard {
    // Allocation targets
    struct AllocationWeights {
        uint16 eventPoolsBPS; // Basis points for event pools
        uint16 venueIncentivesBPS; // Basis points for venue incentives
        uint16 publicGoodsBPS; // Basis points for public goods
        uint16 treasuryBPS; // Basis points for treasury
    }

    AllocationWeights public weights;

    // Pools
    uint256 public eventPoolBalance;
    uint256 public venueIncentivesBalance;
    uint256 public publicGoodsBalance;
    uint256 public treasuryBalance;

    // Event allocations
    mapping(uint256 => uint256) public eventAllocations; // eventId => allocated MON
    mapping(address => bool) public authorizedEvents; // event contracts
    mapping(address => bool) public authorizedVenues; // venue addresses

    address public yieldStrategy;
    address public treasury;

    // Stats
    uint256 public totalAllocated;
    uint256 public totalDistributed;

    event YieldReceived(uint256 amount, uint256 timestamp);
    event AllocatedToPool(string pool, uint256 amount);
    event EventClaimed(uint256 indexed eventId, address recipient, uint256 amount);
    event VenueIncentiveClaimed(address indexed venue, uint256 amount);
    event WeightsUpdated(uint16 events, uint16 venues, uint16 publicGoods, uint16 treasury);
    event EventAuthorized(address indexed eventContract, bool authorized);
    event VenueAuthorized(address indexed venue, bool authorized);

    error Unauthorized();
    error InvalidWeights();
    error InsufficientBalance();
    error ZeroAddress();

    constructor(address _yieldStrategy, address _treasury) Ownable(msg.sender) {
        if (_yieldStrategy == address(0) || _treasury == address(0)) revert ZeroAddress();
        yieldStrategy = _yieldStrategy;
        treasury = _treasury;

        // Default allocation: 40% events, 30% venues, 20% public goods, 10% treasury
        weights = AllocationWeights({
            eventPoolsBPS: 4000,
            venueIncentivesBPS: 3000,
            publicGoodsBPS: 2000,
            treasuryBPS: 1000
        });
    }

    // ========== YIELD ROUTING ==========

    /**
     * @notice Receive and allocate yield from YieldStrategy
     * @dev Called by YieldStrategy after harvest
     */
    receive() external payable {
        if (msg.sender != yieldStrategy) revert Unauthorized();

        uint256 amount = msg.value;
        totalAllocated += amount;

        // Allocate to pools based on weights
        uint256 toEvents = (amount * weights.eventPoolsBPS) / 10000;
        uint256 toVenues = (amount * weights.venueIncentivesBPS) / 10000;
        uint256 toPublicGoods = (amount * weights.publicGoodsBPS) / 10000;
        uint256 toTreasury = (amount * weights.treasuryBPS) / 10000;

        eventPoolBalance += toEvents;
        venueIncentivesBalance += toVenues;
        publicGoodsBalance += toPublicGoods;
        treasuryBalance += toTreasury;

        emit YieldReceived(amount, block.timestamp);
        emit AllocatedToPool("events", toEvents);
        emit AllocatedToPool("venues", toVenues);
        emit AllocatedToPool("publicGoods", toPublicGoods);
        emit AllocatedToPool("treasury", toTreasury);
    }

    /**
     * @notice Manually route yield (admin)
     * @param amount Amount to route
     */
    function routeYield(uint256 amount) external payable onlyOwner {
        require(msg.value == amount, "Amount mismatch");
        // Allocate like receive()
        uint256 toEvents = (amount * weights.eventPoolsBPS) / 10000;
        uint256 toVenues = (amount * weights.venueIncentivesBPS) / 10000;
        uint256 toPublicGoods = (amount * weights.publicGoodsBPS) / 10000;
        uint256 toTreasury = (amount * weights.treasuryBPS) / 10000;

        eventPoolBalance += toEvents;
        venueIncentivesBalance += toVenues;
        publicGoodsBalance += toPublicGoods;
        treasuryBalance += toTreasury;

        totalAllocated += amount;
    }

    // ========== EVENT ALLOCATIONS ==========

    /**
     * @notice Allocate funds to specific event
     * @param eventId Event ID
     * @param amount MON amount to allocate
     * @dev Called by authorized event contracts or admin
     */
    function allocateToEvent(uint256 eventId, uint256 amount) external {
        if (!authorizedEvents[msg.sender] && msg.sender != owner()) revert Unauthorized();
        if (amount > eventPoolBalance) revert InsufficientBalance();

        eventPoolBalance -= amount;
        eventAllocations[eventId] += amount;
    }

    /**
     * @notice Claim allocated event funds
     * @param eventId Event ID
     * @param recipient Recipient address
     * @return amount Amount claimed
     */
    function claimEventFunds(uint256 eventId, address recipient) external nonReentrant returns (uint256 amount) {
        if (!authorizedEvents[msg.sender]) revert Unauthorized();

        amount = eventAllocations[eventId];
        if (amount == 0) revert InsufficientBalance();

        delete eventAllocations[eventId];
        totalDistributed += amount;

        payable(recipient).transfer(amount);
        emit EventClaimed(eventId, recipient, amount);
    }

    /**
     * @notice Get event allocation
     * @param eventId Event ID
     * @return allocation Allocated amount
     */
    function getEventAllocation(uint256 eventId) external view returns (uint256 allocation) {
        return eventAllocations[eventId];
    }

    // ========== VENUE INCENTIVES ==========

    /**
     * @notice Claim venue incentive
     * @param amount Amount to claim
     */
    function claimVenueIncentive(uint256 amount) external nonReentrant {
        if (!authorizedVenues[msg.sender]) revert Unauthorized();
        if (amount > venueIncentivesBalance) revert InsufficientBalance();

        venueIncentivesBalance -= amount;
        totalDistributed += amount;

        payable(msg.sender).transfer(amount);
        emit VenueIncentiveClaimed(msg.sender, amount);
    }

    // ========== PUBLIC GOODS ==========

    /**
     * @notice Distribute public goods funds
     * @param recipients Array of recipient addresses
     * @param amounts Array of amounts
     */
    function distributePublicGoods(address[] calldata recipients, uint256[] calldata amounts)
        external
        onlyOwner
        nonReentrant
    {
        require(recipients.length == amounts.length, "Length mismatch");

        uint256 total = 0;
        for (uint256 i = 0; i < amounts.length; i++) {
            total += amounts[i];
        }

        if (total > publicGoodsBalance) revert InsufficientBalance();
        publicGoodsBalance -= total;

        for (uint256 i = 0; i < recipients.length; i++) {
            payable(recipients[i]).transfer(amounts[i]);
            totalDistributed += amounts[i];
        }
    }

    // ========== TREASURY ==========

    /**
     * @notice Withdraw treasury funds
     */
    function withdrawTreasury() external onlyOwner nonReentrant {
        uint256 amount = treasuryBalance;
        treasuryBalance = 0;
        totalDistributed += amount;

        payable(treasury).transfer(amount);
    }

    // ========== ADMIN FUNCTIONS ==========

    /**
     * @notice Update allocation weights
     * @param _eventPoolsBPS Events allocation (basis points)
     * @param _venueIncentivesBPS Venues allocation (basis points)
     * @param _publicGoodsBPS Public goods allocation (basis points)
     * @param _treasuryBPS Treasury allocation (basis points)
     */
    function setAllocationWeights(
        uint16 _eventPoolsBPS,
        uint16 _venueIncentivesBPS,
        uint16 _publicGoodsBPS,
        uint16 _treasuryBPS
    ) external onlyOwner {
        if (_eventPoolsBPS + _venueIncentivesBPS + _publicGoodsBPS + _treasuryBPS != 10000) {
            revert InvalidWeights();
        }

        weights = AllocationWeights({
            eventPoolsBPS: _eventPoolsBPS,
            venueIncentivesBPS: _venueIncentivesBPS,
            publicGoodsBPS: _publicGoodsBPS,
            treasuryBPS: _treasuryBPS
        });

        emit WeightsUpdated(_eventPoolsBPS, _venueIncentivesBPS, _publicGoodsBPS, _treasuryBPS);
    }

    /**
     * @notice Authorize event contract
     * @param eventContract Event contract address
     * @param authorized Authorization status
     */
    function setAuthorizedEvent(address eventContract, bool authorized) external onlyOwner {
        authorizedEvents[eventContract] = authorized;
        emit EventAuthorized(eventContract, authorized);
    }

    /**
     * @notice Authorize venue
     * @param venue Venue address
     * @param authorized Authorization status
     */
    function setAuthorizedVenue(address venue, bool authorized) external onlyOwner {
        authorizedVenues[venue] = authorized;
        emit VenueAuthorized(venue, authorized);
    }

    /**
     * @notice Update treasury address
     * @param _treasury New treasury address
     */
    function setTreasury(address _treasury) external onlyOwner {
        if (_treasury == address(0)) revert ZeroAddress();
        treasury = _treasury;
    }

    /**
     * @notice Emergency withdraw (admin only)
     */
    function emergencyWithdraw() external onlyOwner {
        payable(owner()).transfer(address(this).balance);
    }

    // ========== VIEW FUNCTIONS ==========

    /**
     * @notice Get current pool balances
     * @return events Event pool balance
     * @return venues Venue incentives balance
     * @return publicGoods Public goods balance
     * @return _treasury Treasury balance
     */
    function getPoolBalances()
        external
        view
        returns (uint256 events, uint256 venues, uint256 publicGoods, uint256 _treasury)
    {
        return (eventPoolBalance, venueIncentivesBalance, publicGoodsBalance, treasuryBalance);
    }

    /**
     * @notice Get allocation weights
     * @return AllocationWeights struct
     */
    function getAllocationWeights() external view returns (AllocationWeights memory) {
        return weights;
    }
}
