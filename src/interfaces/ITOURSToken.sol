// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/**
 * @title ITOURSToken
 * @notice Interface for the TOURS governance/utility token
 */
interface ITOURSToken is IERC20 {
    /**
     * @notice Mint new TOURS tokens
     * @param to Recipient address
     * @param amount Amount to mint
     */
    function mint(to address, uint256 amount) external;

    /**
     * @notice Burn TOURS tokens
     * @param amount Amount to burn
     */
    function burn(uint256 amount) external;

    /**
     * @notice Get total circulating supply
     * @return supply Total supply
     */
    function totalSupply() external view returns (uint256 supply);
}
