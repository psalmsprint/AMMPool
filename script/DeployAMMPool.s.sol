// SPDX-License-Identifier: MIT

pragma solidity ^0.8.30;

import {Script} from "forge-std/Script.sol";
import {HelperConfig} from "./HelperConfig.s.sol";
import {AMMPool} from "../src/AMMPool.sol";

contract DeployAMMPool is Script {
	
	function run() external returns(AMMPool, HelperConfig){
		HelperConfig helperConfig = new HelperConfig();
		
		(
			address owner,
			address usdc,
			address protocolAddress,
			uint256 feeRate
		) = helperConfig.activeNetworkConfig();
		
		vm.startBroadcast();
		
		AMMPool ammPool = new AMMPool(
			owner,
			usdc,
			protocolAddress,
			feeRate
		);
		vm.stopBroadcast();
		
		return (ammPool, helperConfig);
	}
}