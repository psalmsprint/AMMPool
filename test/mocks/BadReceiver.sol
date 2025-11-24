// SPDX-License-Identifier: MIT

import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";

pragma solidity ^0.8.30;


contract ETHBadReceiver {
	
	fallback() external payable {
		revert();
	}
	
	receive() external payable {
		revert();
	}
}


contract USDCBadReceiver is ERC20Mock {

	bool public shouldFailTransfer;
    
    function setShouldFailTransfer(bool _shouldFail) external {
        shouldFailTransfer = _shouldFail;
    }
    
    function transfer(address to, uint256 value) public view override returns (bool) {
        if (shouldFailTransfer) {
            return false; // Return false to simulate failure
        }
        return false;
    }
	
}

contract USDCBadReceiverForAddLiquidity is ERC20Mock{

	bool public shouldFailTransfer;
    
    function setShouldFailTransfer(bool _shouldFail) external {
        shouldFailTransfer = _shouldFail;
    }
	
	function transferFrom(address from, address to, uint256 value) public view override returns (bool) {
		if(shouldFailTransfer){
			return false;
		}
        return false;
    }
}
