// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "../src/core/PassportNFTv2.sol";

/**
 * @title DeployPassportNFTv2
 * @notice Deployment script for PassportNFTv2 on Monad testnet
 * @dev Usage:
 * forge script script/DeployPassportNFTv2.s.sol:DeployPassportNFTv2 --rpc-url $MONAD_RPC --broadcast --verify -vvvv
 */
contract DeployPassportNFTv2 is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        address toursToken = vm.envAddress("TOURS_TOKEN_ADDRESS");
        address yieldStrategy = vm.envAddress("YIELD_STRATEGY_ADDRESS");

        console.log("========================================");
        console.log("DEPLOYING PassportNFTv2");
        console.log("========================================");
        console.log("Deployer:", deployer);
        console.log("TOURS Token:", toursToken);
        console.log("Yield Strategy:", yieldStrategy);
        console.log("========================================");

        vm.startBroadcast(deployerPrivateKey);

        PassportNFTv2 passportNFT = new PassportNFTv2(toursToken, yieldStrategy);
        console.log("\nPassportNFTv2 deployed at:", address(passportNFT));

        vm.stopBroadcast();

        console.log("\n========================================");
        console.log("DEPLOYMENT SUMMARY");
        console.log("========================================");
        console.log("PassportNFTv2:", address(passportNFT));
        console.log("Owner:", passportNFT.owner());
        console.log("TOURS Token:", address(passportNFT.toursToken()));
        console.log("Yield Strategy:", address(passportNFT.yieldStrategy()));
        console.log("Mint Price:", passportNFT.MINT_PRICE());
        console.log("========================================");
        console.log("\nNext steps:");
        console.log("1. Contract will be auto-verified on Monadscan");
        console.log("2. Update your .env with NEXT_PUBLIC_PASSPORT_NFT_V2=", address(passportNFT));
        console.log("3. Test minting: passportNFT.mint{value: 0.01 ether}(...)");
        console.log("========================================");
    }
}
