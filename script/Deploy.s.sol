// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import {LendingPool} from "../src/LendingPool.sol";
import {InterestRateModel} from "../src/InterestRateModel.sol";

/**
 * @title DeployScript
 * @notice Deploys the InterestRateModel and LendingPool contracts.
 * @dev Usage: forge script script/Deploy.s.sol --rpc-url <RPC_URL> --broadcast
 */
contract DeployScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");

        vm.startBroadcast(deployerPrivateKey);

        // 1. Deploy Interest Rate Model
        InterestRateModel rateModel = new InterestRateModel();
        console.log("InterestRateModel deployed at:", address(rateModel));

        // 2. Deploy Lending Pool with the rate model
        LendingPool pool = new LendingPool(address(rateModel));
        console.log("LendingPool deployed at:", address(pool));

        vm.stopBroadcast();

        // Log deployment summary
        console.log("========================================");
        console.log("  DEPLOYMENT COMPLETE");
        console.log("========================================");
        console.log("  Owner:", pool.owner());
        console.log("  Collateral Factor:", pool.COLLATERAL_FACTOR());
        console.log("  Liquidation Bonus:", pool.LIQUIDATION_BONUS());
        console.log("========================================");
    }
}
