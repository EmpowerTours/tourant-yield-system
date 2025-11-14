// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;
import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721URIStorage} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

interface IEmpowerToursYieldStrategy {
    function stakeWithNFT(address nftAddress, uint256 nftTokenId, uint256 toursAmount) external returns (uint256);
    function getPortfolioValue(address user) external view returns (uint256);
}

contract PassportNFTv2 is ERC721, ERC721URIStorage, Ownable {
    using SafeERC20 for IERC20;

    uint256 public constant MINT_PRICE = 0.01 ether;
    uint256 private _tokenIdCounter;

    IERC20 public toursToken;
    IEmpowerToursYieldStrategy public yieldStrategy;

    struct PassportMetadata {
        string countryCode;
        string countryName;
        string region;
        string continent;
        uint256 mintedAt;
    }

    struct VenueStamp {
        string location;
        string eventType;
        address artist;
        uint256 timestamp;
        bool verified;
    }

    mapping(uint256 => PassportMetadata) public passportData;
    mapping(address => mapping(string => uint256)) public userPassports;
    mapping(uint256 => VenueStamp[]) public passportStamps;
    mapping(uint256 => uint256) public passportStakedAmount;

    event PassportMinted(
        uint256 indexed tokenId,
        address indexed owner,
        string countryCode,
        string countryName,
        string region,
        string continent
    );
    event PassportStaked(uint256 indexed tokenId, uint256 amount, uint256 positionId);
    event VenueStampAdded(uint256 indexed tokenId, string location, string eventType, uint256 timestamp);

    constructor(address _toursToken, address _yieldStrategy) ERC721("EmpowerTours Passport", "ETPASS") Ownable(msg.sender) {
        require(_toursToken != address(0), "Invalid TOURS");
        require(_yieldStrategy != address(0), "Invalid strategy");
        toursToken = IERC20(_toursToken);
        yieldStrategy = IEmpowerToursYieldStrategy(_yieldStrategy);
    }

    function mint(
        address to,
        string memory countryCode,
        string memory countryName,
        string memory region,
        string memory continent,
        string memory uri
    ) external payable returns (uint256) {
        require(msg.value >= MINT_PRICE, "Insufficient payment");
        require(to != address(0), "Invalid recipient");
        require(userPassports[to][countryCode] == 0, "Already own passport for this country");

        _tokenIdCounter++;
        uint256 tokenId = _tokenIdCounter;
        _safeMint(to, tokenId);
        _setTokenURI(tokenId, uri);

        passportData[tokenId] = PassportMetadata({
            countryCode: countryCode,
            countryName: countryName,
            region: region,
            continent: continent,
            mintedAt: block.timestamp
        });

        userPassports[to][countryCode] = tokenId;

        emit PassportMinted(tokenId, to, countryCode, countryName, region, continent);
        return tokenId;
    }

    function hasPassport(address user, string memory countryCode) public view returns (bool) {
        return userPassports[user][countryCode] != 0;
    }

    function getPassportData(uint256 tokenId) public view returns (PassportMetadata memory) {
        require(_ownerOf(tokenId) != address(0), "Token does not exist");
        return passportData[tokenId];
    }

    function stakeWithPassport(uint256 tokenId, uint256 toursAmount) external returns (uint256 positionId) {
        require(_ownerOf(tokenId) == msg.sender, "Not passport owner");
        require(toursAmount > 0, "Amount must be > 0");
        toursToken.safeTransferFrom(msg.sender, address(this), toursAmount);
        toursToken.approve(address(yieldStrategy), toursAmount);
        positionId = yieldStrategy.stakeWithNFT(address(this), tokenId, toursAmount);
        passportStakedAmount[tokenId] += toursAmount;

        emit PassportStaked(tokenId, toursAmount, positionId);
        return positionId;
    }

    function addVenueStamp(uint256 tokenId, string memory location, string memory eventType, address artist, bool verified) external {
        require(_ownerOf(tokenId) != address(0), "Token does not exist");
        require(msg.sender == owner() || msg.sender == address(yieldStrategy) || msg.sender == _ownerOf(tokenId), "Unauthorized");
        passportStamps[tokenId].push(VenueStamp({
            location: location,
            eventType: eventType,
            artist: artist,
            timestamp: block.timestamp,
            verified: verified
        }));
        emit VenueStampAdded(tokenId, location, eventType, block.timestamp);
    }

    function getPassportStamps(uint256 tokenId) external view returns (VenueStamp[] memory) {
        require(_ownerOf(tokenId) != address(0), "Token does not exist");
        return passportStamps[tokenId];
    }

    function getStampCount(uint256 tokenId) external view returns (uint256) {
        require(_ownerOf(tokenId) != address(0), "Token does not exist");
        return passportStamps[tokenId].length;
    }

    function getPassportPortfolioValue(uint256 tokenId) external view returns (uint256) {
        address ownerAddr = _ownerOf(tokenId);
        require(ownerAddr != address(0), "Token does not exist");
        uint256 baseValue = yieldStrategy.getPortfolioValue(ownerAddr);
        uint256 stampCount = passportStamps[tokenId].length;
        uint256 boostPercent = stampCount > 10 ? 100 : stampCount * 10;
        uint256 boost = (baseValue * boostPercent) / 100;
        return baseValue + boost;
    }

    function getCreditScore(uint256 tokenId) external view returns (uint256) {
        require(_ownerOf(tokenId) != address(0), "Token does not exist");
        uint256 stakedUnits = passportStakedAmount[tokenId] / 1e18;
        uint256 stampBonus = passportStamps[tokenId].length * 10;

        uint256 verifiedBonus = 0;
        for (uint256 i = 0; i < passportStamps[tokenId].length; i++) {
            if (passportStamps[tokenId][i].verified) {
                verifiedBonus += 5;
            }
        }
        return 100 + stakedUnits + stampBonus + verifiedBonus;
    }

    function getPassportStakedAmount(uint256 tokenId) external view returns (uint256) {
        require(_ownerOf(tokenId) != address(0), "Token does not exist");
        return passportStakedAmount[tokenId];
    }

    function updateYieldStrategy(address newStrategy) external onlyOwner {
        require(newStrategy != address(0), "Invalid address");
        yieldStrategy = IEmpowerToursYieldStrategy(newStrategy);
    }

    function withdrawEth() external onlyOwner {
        uint256 balance = address(this).balance;
        require(balance > 0, "No ETH to withdraw");
        (bool success, ) = payable(owner()).call{value: balance}("");
        require(success, "Withdrawal failed");
    }

    function rescueERC20(address token) external onlyOwner {
        require(token != address(toursToken), "Cannot rescue TOURS");
        uint256 balance = IERC20(token).balanceOf(address(this));
        require(balance > 0, "No tokens");
        IERC20(token).safeTransfer(owner(), balance);
    }

    function getTotalSupply() external view returns (uint256) {
        return _tokenIdCounter;
    }

    // Override required functions

    function tokenURI(uint256 tokenId) public view override(ERC721, ERC721URIStorage) returns (string memory) {
        return super.tokenURI(tokenId);
    }

    function supportsInterface(bytes4 interfaceId) public view override(ERC721, ERC721URIStorage) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}
