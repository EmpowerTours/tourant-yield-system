// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "../src/core/EmpowerToursYieldStrategyV2.sol";

/**
 * @title DeployYieldStrategyV2
 * @notice Deployment script for EmpowerToursYieldStrategyV2 on Monad testnet
 * @dev V2 adds beneficiary parameter to stakeWithNFT for Safe-based delegated staking
 *
 * Usage:
 * forge script script/DeployYieldStrategyV2.s.sol:DeployYieldStrategyV2 \
 *   --rpc-url $MONAD_RPC \
 *   --broadcast \
 *   --verify \
 *   --etherscan-api-key $MONADSCAN_API_KEY \
 *   -vvvv
 */
contract DeployYieldStrategyV2 is Script {
    // Kintsu StakedMonadV2 on Monad testnet
    address public constant KINTSU = 0xe1d2439b75fb9746e7Bc6cB777Ae10AA7f7ef9c5;

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        address toursToken = vm.envAddress("TOURS_TOKEN_ADDRESS");
        address dragonRouter = vm.envOr("NEXT_PUBLIC_DRAGON_ROUTER", address(0x00EA77CfCD29d461250B85D3569D0E235d8Fbd1e));
        address passportNFT = vm.envOr("NEXT_PUBLIC_PASSPORT_NFT_V2", address(0x04a8983587B79cd0a4927AE71040caf3baA613f1));

        console.log("========================================");
        console.log("DEPLOYING EmpowerToursYieldStrategyV2");
        console.log("========================================");
        console.log("Deployer:", deployer);
        console.log("TOURS Token:", toursToken);
        console.log("Dragon Router:", dragonRouter);
        console.log("Passport NFT:", passportNFT);
        console.log("Kintsu:", KINTSU);
        console.log("========================================");

        vm.startBroadcast(deployerPrivateKey);

        EmpowerToursYieldStrategyV2 yieldStrategy = new EmpowerToursYieldStrategyV2(
            toursToken,
            dragonRouter,
            passportNFT
        );

        console.log("\nEmpowerToursYieldStrategyV2 deployed at:", address(yieldStrategy));

        vm.stopBroadcast();

        console.log("\n========================================");
        console.log("DEPLOYMENT SUMMARY");
        console.log("========================================");
        console.log("YieldStrategyV2:", address(yieldStrategy));
        console.log("Owner:", yieldStrategy.owner());
        console.log("TOURS Token:", address(yieldStrategy.toursToken()));
        console.log("Dragon Router:", yieldStrategy.dragonRouter());
        console.log("Passport NFT:", yieldStrategy.passportNFT());
        console.log("Kintsu:", address(yieldStrategy.KINTSU()));
        console.log("Min Deposit:", yieldStrategy.MIN_DEPOSIT());
        console.log("Performance Fee:", yieldStrategy.PERFORMANCE_FEE_BPS(), "bps (10%)");
        console.log("========================================");
        console.log(unicode"\n🎯 KEY FEATURE: Beneficiary Parameter");
        console.log("========================================");
        console.log("Function signature:");
        console.log("stakeWithNFT(address nftAddress, uint256 passportId, uint256 toursAmount, address beneficiary)");
        console.log("");
        console.log("How it works:");
        console.log("1. Safe (msg.sender) transfers TOURS tokens");
        console.log("2. Beneficiary (NFT owner) gets the staking position");
        console.log("3. NFT stays with owner - no transfer needed!");
        console.log("4. Fixes 0x177e802f error (Passport NFT transfer restriction)");
        console.log("========================================");
        console.log("\nNext steps:");
        console.log("1. Contract will be auto-verified on Monadscan");
        console.log("2. Update your .env:");
        console.log("   NEXT_PUBLIC_YIELD_STRATEGY_V2=", address(yieldStrategy));
        console.log("3. Update Safe API calls to use new signature");
        console.log("4. Test delegation flow:");
        console.log("   - Safe approves TOURS to YieldStrategyV2");
        console.log("   - Safe calls stakeWithNFT(..., beneficiary=userAddress)");
        console.log("   - User receives staking position without NFT transfer");
        console.log("========================================");
    }
}
