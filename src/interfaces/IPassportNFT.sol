// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/**
 * @title IPassportNFT
 * @notice Interface for EmpowerTours Passport NFT v2
 */
interface IPassportNFT {
    struct Stamp {
        string venue;
        string artist;
        string location;
        uint256 timestamp;
        uint256 eventId;
    }

    /**
     * @notice Mint a new passport NFT
     * @return tokenId ID of minted passport
     */
    function mint() external payable returns (uint256 tokenId);

    /**
     * @notice Add a venue stamp to passport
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
    ) external;

    /**
     * @notice Get passport stamps
     * @param tokenId Passport token ID
     * @return stamps Array of stamps
     */
    function getStamps(uint256 tokenId) external view returns (Stamp[] memory stamps);

    /**
     * @notice Get portfolio value for passport
     * @param tokenId Passport token ID
     * @return value Estimated portfolio value in MON
     */
    function getPortfolioValue(uint256 tokenId) external view returns (uint256 value);

    /**
     * @notice Get credit score based on activity
     * @param tokenId Passport token ID
     * @return score Credit score (0-1000)
     */
    function getCreditScore(uint256 tokenId) external view returns (uint256 score);
}
