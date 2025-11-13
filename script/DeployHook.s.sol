// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "../src/hooks/TravelRewardsHook.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";

/**
 * @title DeployHook
 * @notice Deployment script for TravelRewardsHook on Monad testnet
 * @dev Requires Uniswap V4 PoolManager to be deployed first
 *
 * Usage:
 * forge script script/DeployHook.s.sol:DeployHook --rpc-url monad_testnet --broadcast --verify
 *
 * Required env vars:
 * - PRIVATE_KEY: Deployer private key
 * - POOL_MANAGER_ADDRESS: Uniswap V4 PoolManager address on Monad
 * - TOURS_TOKEN_ADDRESS: TOURSToken address (from Deploy.s.sol)
 * - PASSPORT_NFT_ADDRESS: PassportNFT address (from Deploy.s.sol)
 * - DRAGON_ROUTER_ADDRESS: DragonRouter address (from Deploy.s.sol)
 */
contract DeployHook is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        address poolManager = vm.envAddress("POOL_MANAGER_ADDRESS");
        address toursToken = vm.envAddress("TOURS_TOKEN_ADDRESS");
        address passportNFT = vm.envAddress("PASSPORT_NFT_ADDRESS");
        address dragonRouter = vm.envAddress("DRAGON_ROUTER_ADDRESS");

        console.log("Deploying TravelRewardsHook to Monad testnet...");
        console.log("Deployer:", deployer);
        console.log("PoolManager:", poolManager);
        console.log("TOURSToken:", toursToken);
        console.log("PassportNFT:", passportNFT);
        console.log("DragonRouter:", dragonRouter);

        vm.startBroadcast(deployerPrivateKey);

        // Deploy TravelRewardsHook
        TravelRewardsHook hook = new TravelRewardsHook(
            IPoolManager(poolManager),
            toursToken,
            passportNFT,
            dragonRouter
        );

        console.log("\nTravelRewardsHook deployed at:", address(hook));

        vm.stopBroadcast();

        console.log("\n========================================");
        console.log("HOOK DEPLOYMENT SUMMARY");
        console.log("========================================");
        console.log("TravelRewardsHook:", address(hook));
        console.log("========================================");
        console.log("\nNext steps:");
        console.log("1. Add hook as TOURS minter: toursToken.addMinter(hookAddress)");
        console.log("2. Create Uniswap V4 pools with this hook");
        console.log("3. Mark event pools: hook.setEventPool(poolId, true)");
        console.log("4. Test swap rewards flow");
        console.log("========================================");
    }
}
