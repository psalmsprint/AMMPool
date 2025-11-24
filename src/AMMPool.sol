// SPDX-License-Identifier: MIT

pragma solidity ^0.8.30;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

	//____________________
	// ERROR
	//____________________
	
error AMMPool__ContractIsPaused();
error AMMPool__IsNotPaused();
error AMMPool__IsPaused();
error AMMPool__InvalidToken();
error AMMPool__InvalidFeeRate();
error AMMPool__ZeroNotAllowed();
error AMMPool__EthExpectedOutPutTooLow();
error AMMPool__SwapFailed();
error AMMPool__InvalidOutPut();
error AMMPool__InsufficientPool();
error AMMPool__InvalidInput();
error AMMPool__LiquidityMintFailed(
	address sender,
	uint256 ethAmount,
	uint256 usdcAmount,
	uint256 liquidityValue
);
error AMMPool__InvalidAddress();
error AMMPool__NotAllowed();
error AMMPool__InvalidMintValue();
error AMMPool__RemoveLiquidityFailed();
error AMMPool__InsufficientLiquidity();
error AMMPool__NoLiquidityFound();
error AMMPool__InsufficientProtocolFee();
error AMMPool__ZeroProtocolFee();
error AMMPool__ApprovalFailed();
error AMMPOOL__ZEroLiquidityCantBeMinted();
	

/*  
* @title AMMPOOL (uinswap version one).
* @author 0xNicos
* @notice A contract used for swaping between ETH and USDC, allow users to deposit liquidity. remove Liquidity protocol chrage 0.3% fee
			on any swap. 
* @dev uses a geometirc mean calculations to get squre root of the first liquidity added. 
*/

contract AMMPool is ReentrancyGuard, Ownable {

	//____________________
	// STATE VARIABLE
	//____________________
	
	bool private s_pause;
	
	IERC20 private immutable i_usdc;
	uint256 private immutable i_feeRate;
	address private immutable i_protocolAddress;
	
	uint256 private constant BASIS_POINT = 10000;
	
	mapping(address user => uint256 balance) private s_lpBalance;
	mapping(address => bool) private s_isUser;
	
	uint256 private s_totalLiquidityShares;
	uint256 private s_usdcPoolReserves;
	uint256 private s_ethPoolReserves;
	
		//____________________
		// EVENTS
		//____________________
		
	event AMMPoolPaused(address indexed sender, bool paused);
	event AMMPoolUnPaused(address indexed sender, bool unPaused);
	event SwapCompleted(address indexed sender, uint256 amount, uint256 outPut);
	event LiquidityMinted(address indexed sender, uint256 ethAmount, uint256 usdcAmount, uint256 liquidityMint);
	event LiquidityRemoved(address indexed sender, uint256 burnAmount, uint256 ethOutput, uint256 usdcOutput);
	
	
	//____________________
	// constructor 
	//____________________
	
	constructor(
		address owner,
		address usdc,
		address protocolAddress,
		uint256 feeRate
	) Ownable(owner) {
		
		if(usdc == address(0)){
			revert AMMPool__InvalidToken();
		}
		
		if(protocolAddress == address(0)){
			revert AMMPool__InvalidAddress();
		}
		
		if(protocolAddress == owner){
			revert AMMPool__NotAllowed();
		}
		
		if(feeRate < 30){
			revert AMMPool__InvalidFeeRate();
		}
		
		i_usdc = IERC20(usdc);
		i_protocolAddress = protocolAddress;
		i_feeRate = feeRate;
	}
	
	//____________________
	// MODIFIER
	//____________________
	
	modifier whenNotPaused() {
		if(s_pause){
			revert AMMPool__ContractIsPaused();
		}
		_;
	}
	
	
	/// notice allows owner to pause all actions for maintanance or upgrade purpose.  
	function pause() public onlyOwner {
	
		// check contract state to aviod dupilcate actions.
		if(s_pause){
			revert AMMPool__IsPaused();
		}
		
		// set the state to true.
		s_pause = true;
		
		// throws and event for the updated state for easy onchain debugging.
		emit AMMPoolPaused(msg.sender, s_pause);
	}
	
	
	/// owner allows all contract intractions to be perfomed again after an upgrade or maintanance has been performed.
	function unPause() public onlyOwner {
	
		// check contract state to aviod dupilcate. 
		if(!s_pause){
			revert AMMPool__IsNotPaused();
		}
		
		// set state to false, allow user intractions.
		s_pause = false;
		
		// update an event for clearity and onchain debugging. 
		emit AMMPoolUnPaused(msg.sender, s_pause);
	}
	
	
	/// allows users to deposit usdc in exchange for eth.
	/// ensure all state are updated and throw an event for transparency.
	function swapExactTokenForEth(
		uint256 amount,
		uint256 minimumExpected
		) public whenNotPaused nonReentrant {
		
		// pull token from user to wallet.
		IERC20(i_usdc).transferFrom(msg.sender, address(this), amount);
		
		// ensure value is not zero
		if(amount == 0){
			revert AMMPool__ZeroNotAllowed();
		}
		
		// read the USDC Pool Reserves.
		uint256 usdcReserve = s_usdcPoolReserves;
		
		// read the ETH Pool Reserves.
		uint256 ethReserve = s_ethPoolReserves;
		
		// record the expected out put.
		uint256 ethOutputAmount = getAmountOut(amount, usdcReserve, ethReserve);
		
		// ensure output is more than or equal to the slippage.
		if(ethOutputAmount < minimumExpected){
			revert AMMPool__InvalidOutPut();
		}
		
		// ensure the usdc pool is updated.
		s_usdcPoolReserves = usdcReserve + amount;
		
		// deduct the out from the eth pool reserves.
		s_ethPoolReserves = ethReserve - ethOutputAmount;
		
		
		// transfer the ETH to the sender. 
		(bool success, ) = payable(msg.sender).call{value: ethOutputAmount}("");
			if(success){
			
				// throw an event. 
				emit SwapCompleted(msg.sender, amount, ethOutputAmount);
			}
				// stop all transaction and throw an error id trnsfer fails. 
				else { revert AMMPool__SwapFailed(); }
		
	}
	
	/// allows user to deposit eth in exhnage for usdc.
	/// ensure all state are updated. throw an event for transparency.
	function swapETHForExactToken(
		uint256 minimumExpected
		) public payable whenNotPaused nonReentrant {
		
		// prevent zero deposit.
		if(msg.value == 0){
			revert AMMPool__ZeroNotAllowed();
		}
		
		// read the ETH pool reserves.
		uint256 ethReserve = s_ethPoolReserves;
		
		// read the USDC pool reserves.
		uint256 usdcReserve = s_usdcPoolReserves;
		
		// read the out put amount.
		uint256 usdcOputAmount = getAmountOut(msg.value, ethReserve, usdcReserve);
		
		// prevent against zero output.
		if(usdcOputAmount == 0){
			revert AMMPool__InvalidOutPut();
		}
		
		// ensure the slippage does is not more than the outPut amount.
		if(usdcOputAmount < minimumExpected){
			revert AMMPool__InvalidOutPut();
		}
		
		// update the ETH pool reserves.
		s_ethPoolReserves = ethReserve + msg.value;
		
		// deduct the out put from the USDC pool reserves.
		s_usdcPoolReserves = usdcReserve - usdcOputAmount;

		// transfer the USDC to the sender.
		(bool success) = IERC20(i_usdc).transfer(msg.sender, usdcOputAmount);
		
			// ensure its successful and emit an events.
			if(success){
				emit SwapCompleted(msg.sender, msg.value, usdcOputAmount);
			}
			
			// ensure transaction revert and all state are reverse upon failure.
			else {revert AMMPool__SwapFailed(); }
	}
	
	
	/// allows users to provide liquidity to the pool. 
	/// enusre all state are updated. 
	function addLiquidity(
		uint256 usdcAmount,
		uint256 minimumExpected
		) public payable whenNotPaused nonReentrant {
		
		// ensure no zero value is provided.
		if(msg.value == 0 || usdcAmount == 0){
			revert AMMPool__InvalidInput();
		}
		
		// store the ETH value.
		uint256 ethAmount = msg.value;
		
		// a local variable for tracking liquidity Minted by user.
		uint256 liquidityMinted;
		
		// ensure first assets act as the pool if there was no previous pool provided.
		if(s_ethPoolReserves == 0 || s_usdcPoolReserves == 0){
			
			// record the squre root of the provided liquidity.
			liquidityMinted = sqrt(usdcAmount * ethAmount);
				
				// update the ETH pool reserves.
				s_ethPoolReserves = ethAmount;
				
				// update the USDC pool reserves.
				s_usdcPoolReserves = usdcAmount;
		}
		
		else {
				
				// record the amount of the ETH liquidit provided.
				uint256 ethLiquidity = (ethAmount * s_totalLiquidityShares) / s_ethPoolReserves;
				
				// redord the amount of the USDC liquidity provided.
				uint256 usdcLiquidity = (usdcAmount * s_totalLiquidityShares) / s_usdcPoolReserves;
				
				// enusre no price manipulation.
				liquidityMinted = ethLiquidity < usdcLiquidity ? ethLiquidity: usdcLiquidity;
				
					// ensure no zero liquidity is minted.
					if(liquidityMinted == 0){
						revert AMMPOOL__ZEroLiquidityCantBeMinted();
					}
					
				// ensure slippage is not more the the liquidity minted.
				if(liquidityMinted < minimumExpected){
					revert AMMPool__InvalidOutPut();
				}
				
				// update the ETH pool reseves.
				s_ethPoolReserves += ethAmount;
				
				// update the usdc pool reseves.
				s_usdcPoolReserves += usdcAmount;
		}
			// send the liquidtyMinted value to the user.
			_mint(msg.sender, liquidityMinted);
			
			// update the total liquidty share.
			s_totalLiquidityShares += liquidityMinted;
		
		// pull the usdc token from user using the transfer from.
		bool success = IERC20(i_usdc).transferFrom(msg.sender, address(this), usdcAmount);
			
			// ensure its successful.
			if(success){
			
				// emit an event for easy tracking.
				emit LiquidityMinted(msg.sender, ethAmount, usdcAmount, liquidityMinted);
			}
			
			else {
					// ensure an error is thrown if transfer from failed.
					revert AMMPool__LiquidityMintFailed(
						msg.sender,
						ethAmount,
						usdcAmount,
						liquidityMinted
					);
			}
	}
	
	
	/// allow users to burn their liquidity pool to provided token.
	function removeLiquidity(
		uint256 lpBurn, 
		uint256 usdcMinimum,
		uint256 ethMinimum
		)public whenNotPaused nonReentrant {
		
		// read the total liquidity shares.
		uint256 totalLp = s_totalLiquidityShares;
		
		// read the usdc reseves pool.
		uint256 usdcReserve = s_usdcPoolReserves;
		
		// read the eth reseve pool.
		uint256 ethReserve = s_ethPoolReserves;
		
		// compute the usdc out put.
		uint256 usdcOut = usdcReserve * lpBurn / totalLp;
		
		// compute the eth out put
		uint256 ethOut = ethReserve * lpBurn / totalLp;
		
		// ensure the slippage is not more than out put.
		if(usdcOut < usdcMinimum){
			revert AMMPool__InvalidOutPut();
		}
		
		// ensure the slippage is not more than the out put.
		if(ethOut < ethMinimum){
			revert AMMPool__InvalidOutPut();
		}
		
		// burn the provided liquidity pool.
		_burn(lpBurn);
		
		// update the usdc reserve pool.
		s_usdcPoolReserves = usdcReserve - usdcOut;
		
		// update the ETH reserve pool.
		s_ethPoolReserves = ethReserve - ethOut;
		
		// transfer usdc to sender.
		bool success = IERC20(i_usdc).transfer(msg.sender, usdcOut);
			
			// ensure it went through
			if(!success){
				revert AMMPool__RemoveLiquidityFailed();
			}
			
			// ensure it went through.
		(bool ethSuccess, ) = payable(msg.sender).call{value: ethOut}("");
			if(!ethSuccess){
				revert AMMPool__RemoveLiquidityFailed();
			}
			
			// emit an event for on chain record tracking. 
			emit LiquidityRemoved(msg.sender, lpBurn, usdcOut, ethOut);
	}
	
	
	/// this allow the contract to send the liquidity value to the caller. 
	function _mint(
		address to,
		uint256 value
		) internal {
		
		// ensure no false address can mint.
		if(to == address(0)){
			revert AMMPool__InvalidAddress();
		}
		
		// ensure value cant be zero.
		if(value == 0){
			revert AMMPool__InvalidMintValue();
		}
		
		// update the user liquidity pool balance.
		s_lpBalance[to] += value;
		
		// update the user as a provider. 
		s_isUser[to] = true;
	}
	
	
	/// user burn their lp tp receiev the token out put. 
	function _burn(uint256 value)
		internal {
		
		// enforce a value greater than zero.
		if(value == 0){
			revert AMMPool__ZeroNotAllowed();
		}
		
		// ensure the balance of sender is sufficient.
		if(s_lpBalance[msg.sender] < value){
			revert AMMPool__InsufficientLiquidity();
		
		}
	
		// ensure the call is caller is a sender.
		if(!s_isUser[msg.sender]){
			revert AMMPool__NoLiquidityFound();
		}
		
		// update the caller balance.
		s_lpBalance[msg.sender] -= value;
		
		// ensure users with zero balance are marked none users.
		if(s_lpBalance[msg.sender] == 0){
			s_isUser[msg.sender] = false;
		}
		
		// update the total liquidity shares.
		s_totalLiquidityShares -= value;
		
	}
	
	function quoteAddLiquidity(uint256 usdcAmount) external view returns(uint256) {
		if (s_ethPoolReserves == 0 || s_usdcPoolReserves == 0){
			return 0;
		}
	
		uint256 requiredEth = (s_ethPoolReserves * usdcAmount) / s_usdcPoolReserves;
		return requiredEth;
	}
	
	
	function quoteRemoveLiquidity(address user) external view returns(uint256, uint256){
		uint256 totalSupply = s_totalLiquidityShares;
		uint256 lpAmount = s_lpBalance[user];
		
		uint256 usdcOut = lpAmount * s_usdcPoolReserves / totalSupply;
		uint256 ethOut = lpAmount * s_ethPoolReserves / totalSupply;
		
		return (usdcOut, ethOut);
		
	}
	
	
	function updateReserves() public onlyOwner whenNotPaused {
		uint256 ethCurrentReserve = address(this).balance;
		uint256 usdcCurrentReserve = IERC20(i_usdc).balanceOf(address(this));
		
		s_ethPoolReserves = ethCurrentReserve;
		s_usdcPoolReserves = usdcCurrentReserve;
	}
	
	
	function getAmountOut(
		uint256 inputAmount,
		uint256 inputReserve,
		uint256 outputReserve
	) internal view returns(uint256) {
    
		if(inputAmount == 0) {
			revert AMMPool__InvalidInput();
		}
		
		if(inputReserve == 0 || outputReserve == 0){ 
			revert AMMPool__ZeroNotAllowed();
		}
		
		uint256 effectiveInput = inputAmount * (BASIS_POINT - i_feeRate) / BASIS_POINT;
    
		uint256 numerator = effectiveInput * outputReserve;
		uint256 denominator = inputReserve + effectiveInput;
    
		return numerator / denominator;
	}
	
	
	
	function getAmountIn(
		uint256 outputAmount,
		uint256 outputReserve,
		uint256 inputReserve
	) internal view returns(uint256) {
		
		if(outputAmount == 0){
			revert AMMPool__InvalidOutPut();
		}
		
		if(outputReserve == 0 || inputReserve == 0){
			revert AMMPool__ZeroNotAllowed();
		}
		
		uint256 numerator = outputAmount * outputReserve;
		uint256 denominator = inputReserve - outputAmount;
		
		uint256 inputAmountBeforeFee = numerator / denominator;
		
		uint256 inputAmount = inputAmountBeforeFee * BASIS_POINT / (BASIS_POINT - i_feeRate);
		
		return inputAmount;
	}
	
	
	/// using geometric mean to calculate the squre root.
	function sqrt(uint256 x) internal pure returns(uint256){
		if(x == 0){
			return 0;
		}
		
		uint256 z = (1 + x) / 2;
		uint256 y = x;
		
		while (z < y){
			y = z;
			z = (x / z + z) / 2;
		}
		
		return y;
	}
	
	
	//____________________
	// Getters Function
	//____________________
	
	function getOwner() external view returns(address) {
		address owner = Ownable.owner();
		return owner;
	}
	
	function getProtocolFeeRate() external view returns(uint256){
		return i_feeRate;
	}
	
	function getTotalLiquidityShare() external view returns(uint256){
		return s_totalLiquidityShares;
	}
	
	function getProtocolAddress() external view returns(address){
		return i_protocolAddress;
	}
	
	function getEthPoolReserves() external view returns(uint256){
		return s_ethPoolReserves;
	}
	
	function getUsdcPoolReserves() external view returns(uint256){
		return s_usdcPoolReserves;
	}
	
	function getUsdcAddress() external view returns(IERC20){
		return i_usdc;
	}
	
	function getUserLpBalance(address user) external view returns (uint256) {
		return s_lpBalance[user];
	}
	
	function getIsUser(address user) external view returns(bool){
		return s_isUser[user];
	}
}