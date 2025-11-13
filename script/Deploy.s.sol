// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "../src/core/TOURSToken.sol";
import "../src/core/PassportNFT.sol";
import "../src/core/EmpowerToursYieldStrategy.sol";
import "../src/core/DragonRouter.sol";

/**
 * @title Deploy
 * @notice Deployment script for Tourant yield system on Monad testnet
 * @dev Deploy order:
 *      1. TOURSToken
 *      2. DragonRouter
 *      3. EmpowerToursYieldStrategy
 *      4. PassportNFT
 *      5. Wire up permissions & authorizations
 *
 * Usage:
 * forge script script/Deploy.s.sol:Deploy --rpc-url monad_testnet --broadcast --verify
 *
 * Required env vars:
 * - PRIVATE_KEY: Deployer private key
 * - MONAD_TESTNET_RPC: Monad testnet RPC URL
 * - TREASURY_ADDRESS: Treasury address for protocol fees
 */
contract Deploy is Script {
    // Kintsu StakedMonadV2 on Monad testnet
    address public constant KINTSU = 0xe1d2439b75fb9746e7Bc6cB777Ae10AA7f7ef9c5;

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        address treasury = vm.envOr("TREASURY_ADDRESS", deployer);

        console.log("Deploying Tourant Yield System to Monad testnet...");
        console.log("Deployer:", deployer);
        console.log("Treasury:", treasury);
        console.log("Kintsu StakedMonadV2:", KINTSU);

        vm.startBroadcast(deployerPrivateKey);

        // 1. Deploy TOURSToken
        console.log("\n1. Deploying TOURSToken...");
        TOURSToken toursToken = new TOURSToken();
        console.log("TOURSToken deployed at:", address(toursToken));
        console.log("Initial supply:", toursToken.totalSupply() / 1e18, "TOURS");

        // 2. Deploy PassportNFT first (with temp strategy address)
        console.log("\n2. Deploying PassportNFT (with temp strategy)...");
        string memory baseURI = "https://api.empowertours.xyz/passport/metadata/";
        PassportNFT passportNFT = new PassportNFT(address(toursToken), address(1), baseURI);
        console.log("PassportNFT deployed at:", address(passportNFT));

        // 3. Deploy DragonRouter
        console.log("\n3. Deploying DragonRouter...");
        DragonRouter dragonRouter = new DragonRouter(address(1), treasury);
        console.log("DragonRouter deployed at:", address(dragonRouter));

        // 4. Deploy EmpowerToursYieldStrategy with correct addresses
        console.log("\n4. Deploying EmpowerToursYieldStrategy...");
        EmpowerToursYieldStrategy strategy =
            new EmpowerToursYieldStrategy(address(toursToken), address(dragonRouter), address(passportNFT));
        console.log("EmpowerToursYieldStrategy deployed at:", address(strategy));

        // 5. Update PassportNFT with correct strategy address
        console.log("\n5. Updating PassportNFT with strategy address...");
        passportNFT.setYieldStrategy(address(strategy));

        // 6. Wire up permissions
        console.log("\n6. Setting up permissions...");

        // Add strategy as TOURS minter
        toursToken.addMinter(address(strategy));
        console.log("Added strategy as TOURS minter");

        // Authorize PassportNFT as stamper (for event integration)
        // Note: Event contracts will be authorized separately
        console.log("PassportNFT stamper authorizations ready for event contracts");

        vm.stopBroadcast();

        // Print deployment summary
        console.log("\n========================================");
        console.log("DEPLOYMENT SUMMARY");
        console.log("========================================");
        console.log("TOURSToken:", address(toursToken));
        console.log("DragonRouter:", address(dragonRouter));
        console.log("EmpowerToursYieldStrategy:", address(strategy));
        console.log("PassportNFT:", address(passportNFT));
        console.log("Kintsu StakedMonadV2:", KINTSU);
        console.log("Treasury:", treasury);
        console.log("========================================");
        console.log("\nNext steps:");
        console.log("1. Verify contracts on MonadScan");
        console.log("2. Get testnet MON from faucet");
        console.log("3. Test deposit flow: strategy.deposit{value: 0.01 ether}()");
        console.log("4. Mint Passport: passportNFT.mint{value: 0.01 ether}()");
        console.log("5. Deploy TravelRewardsHook (requires Uniswap V4 PoolManager)");
        console.log("6. Authorize event contracts as stampers");
        console.log("========================================");
    }
}
