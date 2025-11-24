// SPDX-License-Identifier: MIT

pragma solidity ^0.8.30;

import {Script} from "forge-std/Script.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";

contract HelperConfig is Script {
	
	struct NetworkConfig{
		address owner;
		address usdc;
		address protocolAddress;
		uint256 feeRate;
	}
	
	
	NetworkConfig public activeNetworkConfig;
	
	constructor() {
		if(block.chainid == 11155111){
			activeNetworkConfig = getSepoliaConfig();
		}
		
		else if (block.chainid == 1){
			activeNetworkConfig = getMainnetETHConfig();
		}
		
		else { activeNetworkConfig = getOrCreateAnvilConfig(); }
	}
	
	function getSepoliaConfig() public pure returns (NetworkConfig memory) {
		NetworkConfig memory sepoliaConfig = NetworkConfig({
			owner: 0xE35855e734118deC8725A40b11087DC9DA04506e,
			usdc: 0x1c7D4B196Cb0C7B01d743Fbc6116a902379C7238,
			protocolAddress: 0x8386eF90353bb0932656a28BF7bC352AAD91c1D4,
			feeRate: 300
		});
		
		return sepoliaConfig;
	}
	 
	
	function getMainnetETHConfig() public pure returns(NetworkConfig memory){
		NetworkConfig memory mainnetETHConfig = NetworkConfig ({
			owner: 0xC7a2e256FF1b3a09eab71f0fD54c0326982De4e9,
			usdc: 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48,
			protocolAddress: 0x8386eF90353bb0932656a28BF7bC352AAD91c1D4,
			feeRate: 300
		});
		
		return mainnetETHConfig;
	}
	
	function getOrCreateAnvilConfig() public returns(NetworkConfig memory) {
	
		if(activeNetworkConfig.usdc != address(0)){
			return activeNetworkConfig;
		}
		
		ERC20Mock usdcMock = new ERC20Mock();
		
		NetworkConfig memory anviConfig = NetworkConfig({
			owner: 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266,
			usdc: address(usdcMock),
			protocolAddress: 0xa0Ee7A142d267C1f36714E4a8F75612F20a79720,
			feeRate: 300
		});
		
		return anviConfig;
	}

}