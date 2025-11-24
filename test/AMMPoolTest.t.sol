// SPDX-License-Identifier: MIT

pragma solidity ^0.8.30;

import {Test, console} from "forge-std/Test.sol";
import {HelperConfig} from "../script/HelperConfig.s.sol";
import {DeployAMMPool} from "../script/DeployAMMPool.s.sol";
import  "../src/AMMPool.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ETHBadReceiver, USDCBadReceiver, USDCBadReceiverForAddLiquidity} from "./mocks/BadReceiver.sol";

contract AMMPoolTest is Test {
	
	DeployAMMPool deployer;
	HelperConfig helperConfig;
	AMMPool ammPool;
	
	address owner;
	address usdc;
	address protocolAddress;
	uint256 feeRate;
	
	bool private s_pause;
	
	uint256 private constant STARTING_USER_BALANCE = 1000 ether;
	uint256 private constant STARTING_USDC_BALANCE = 1000000e6;
	uint256 private constant USDCDEPOSITFEE = 1000e6;
	uint256 private constant ETH_DEPOSIT_FEE = 0.1 ether;
	uint256 private constant ETH_LIQUIDITY_AMOUNT = 100 ether;
	uint256 private constant USDC_LIQUIDITY_AMOUNT = 1000e6;
	uint256 private constant BASIS_POINT = 10000;
	
	uint256 private minimumUsdcExpected = 990e6;
	uint256 private minimumETHExpected = 0.5 ether;
	
	address public user = makeAddr("user");
	address private mike = makeAddr("mike");
	
	event AMMPoolPaused(address indexed sender, bool paused);
	event AMMPoolUnPaused(address indexed sender, bool unPaused);
	event SwapCompleted(address indexed sender, uint256 amount, uint256 outPut);
	event LiquidityMinted(address indexed sender, uint256 ethAmount, uint256 usdcAmount, uint256 liquidityMint);
	event LiquidityRemoved(address indexed sender, uint256 burnAmount, uint256 ethOutput, uint256 usdcOutput);
	
	
	function setUp() external {
		deployer = new DeployAMMPool();
		(ammPool, helperConfig) = deployer.run();
		
		(
			owner,
			usdc,
			protocolAddress,
			feeRate
		) = helperConfig.activeNetworkConfig();
		
		
		vm.deal(address(ammPool), STARTING_USER_BALANCE);
		vm.deal(user, STARTING_USER_BALANCE);
		ERC20(usdc)._mint(address(ammPool), STARTING_USDC_BALANCE);
		ERC20(usdc)._mint(user, STARTING_USDC_BALANCE);
				
		ERC20(usdc)._mint(mike, STARTING_USDC_BALANCE);
		vm.deal(mike, STARTING_USER_BALANCE);
		
	}
	
	modifier approved() {
		
		vm.prank(user);
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		_;
	}
	
	modifier liquidiyAdded() {
		vm.prank(user);
		ammPool.addLiquidity{value: ETH_LIQUIDITY_AMOUNT} (USDC_LIQUIDITY_AMOUNT, minimumETHExpected);
		_;
	}
	
	//________________________
	// CONSTRUCTOR 
	//________________________
	
	function testConstructorRevertWhenOwnerIsAddressZero() public {
		vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
		new AMMPool(
			address(0),
			usdc,
			protocolAddress,
			feeRate
		);
	}
	
	function testConstructorRevertWhenUsdcAddressIsZero() public {
		vm.expectRevert(AMMPool__InvalidToken.selector);
		new AMMPool(
			owner,
			address(0),
			protocolAddress,
			feeRate
		);
	}
	
	function testRevertWhenProtocolAddressIsZero() public {
		vm.expectRevert(AMMPool__InvalidAddress.selector);
		new AMMPool(
			owner,
			usdc,
			address(0),
			feeRate
		);
	}
	
	function testRevertWhenProtocolAddressIsOwner() public {
		vm.expectRevert(AMMPool__NotAllowed.selector);
		new AMMPool(
			owner,
			usdc,
			owner,
			feeRate
		);
	}
	
	function testRevertWhenFeeRateIsBelowPercentage() public {
		vm.expectRevert(AMMPool__InvalidFeeRate.selector);
		new AMMPool(
			owner,
			usdc,
			protocolAddress,
			19
		);
	}
	
	function testConstructorPassedAndUpdateState() public {
		new AMMPool(
			owner,
			usdc,
			protocolAddress,
			feeRate
		);
		
		assertEq(ammPool.getOwner(), owner);
		assertEq(ammPool.getProtocolAddress(), protocolAddress);
		assertEq(ammPool.getProtocolFeeRate(), feeRate);
		assert(ammPool.getUsdcAddress() == IERC20(usdc));
	}
	
	
	//________________________
	// PAUSE
	//________________________
	
	function testPauseRevertWhenContractIsPaused() public {
		vm.prank(owner);
		ammPool.pause();
		
		vm.prank(owner);
		vm.expectRevert(AMMPool__IsPaused.selector);
		ammPool.pause();
	}
	
	function testPuasePassedAndEmitEvent() public {
		
		vm.expectEmit(true, false, false, false);
		emit AMMPoolPaused(owner, s_pause);
		
		vm.prank(owner);
		ammPool.pause();
		
	}
	
	function testPuseRevertWhenRandomUserCalled() public {
		
		vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user));
		vm.prank(user);
		ammPool.pause();
		
	}
	
	//________________________
	// UNPAUSE
	//________________________
	
	function testUnPauseRevertWhenContractIsNotPause() public {
		vm.prank(owner);
		vm.expectRevert(AMMPool__IsNotPaused.selector);
		ammPool.unPause();
	}
	
	function testUnpausePassedAndEmitEvent() public {
		vm.prank(owner);
		ammPool.pause();
		
		vm.expectEmit(true, true, false, false);
		emit AMMPoolUnPaused(owner, s_pause);
		
		vm.prank(owner);
		ammPool.unPause();
	}
	
	function testUnPauseRevertWhenCalledByARandomUser() public {
		vm.prank(mike);
		vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, mike));
		ammPool.unPause();
		
	}
	
	
	//________________________
	// SwapExactTokenForEth
	//________________________
	
	function testSwapExactTokenForEthRevertWhenContractIsPaused() public {
		vm.prank(owner);
		ammPool.pause();
	
		vm.prank(user);
		vm.expectRevert(AMMPool__ContractIsPaused.selector);
		ammPool.swapExactTokenForEth( USDCDEPOSITFEE, 999);
	}
	
	function testSwapExactTokenForEthRevertWhenAmountIsZero() public {
		vm.prank(user);
		vm.expectRevert(AMMPool__ZeroNotAllowed.selector);
		ammPool.swapExactTokenForEth(0, 100);
	}
	
	function testSwapExactTokenForEthRevertWhenOutPutAmountIsLessThanMinimum() public {
		AMMPool amPool = new AMMPool(
			owner,
			usdc,
			protocolAddress,
			feeRate
		);
		
		vm.prank(user);
		ERC20(usdc).approve(address(amPool), STARTING_USDC_BALANCE);
		
		vm.prank(user);
		amPool.addLiquidity{value: 100 ether}(2000e6, 1000e6);
		
		    uint256 expectedOut = amPool.getAmountOut(1000e6, 2000e6, 100 ether);
			console.log("Expected ETH output:", expectedOut);
	
		vm.prank(user);
		vm.expectRevert(AMMPool__InvalidOutPut.selector);
		amPool.swapExactTokenForEth(1000e6, expectedOut + 1 ether);
	}
	
	function testSwapExactTokenForEthEmitEvents() public {
		vm.startPrank(user);
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		
		ammPool.addLiquidity{value: 100 ether}(2000e6, 500e6);
		
		vm.expectEmit(true, true, true, false);
		emit SwapCompleted(user, USDCDEPOSITFEE, minimumETHExpected);
		
		ammPool.swapExactTokenForEth(USDCDEPOSITFEE, minimumETHExpected);
		
		vm.stopPrank();
		
	}
	
	function testSwapExactTokenForETHPassedAndUpdateState() public approved liquidiyAdded{
		
		uint256 initialETHReserve = ammPool.getEthPoolReserves();
		
		vm.prank(user);
		ammPool.swapExactTokenForEth(USDCDEPOSITFEE, minimumETHExpected);
		
		uint256 outputAmount = ammPool.getAmountOut(USDCDEPOSITFEE, USDC_LIQUIDITY_AMOUNT, ETH_LIQUIDITY_AMOUNT);
		uint256 expectedOutput = initialETHReserve - outputAmount;
		
		uint256 expectedUsdcReserves = USDC_LIQUIDITY_AMOUNT + USDCDEPOSITFEE;
		
		assertEq(ammPool.getEthPoolReserves(), expectedOutput);
		assertEq(ammPool.getUsdcPoolReserves(), expectedUsdcReserves);
	}
	
	function testSwapExactTokenForEthRevertWhenCallFailed() public {
		
		ETHBadReceiver badReceiver = new ETHBadReceiver();
		
		ERC20(usdc)._mint(address(badReceiver), STARTING_USDC_BALANCE);
		vm.deal(address(badReceiver), STARTING_USER_BALANCE);
		
		vm.startPrank(address(badReceiver));
		
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		
		ammPool.addLiquidity{value: ETH_LIQUIDITY_AMOUNT}(USDC_LIQUIDITY_AMOUNT, minimumETHExpected);
		
		vm.expectRevert(AMMPool__SwapFailed.selector);
		ammPool.swapExactTokenForEth(USDCDEPOSITFEE, 0.1 ether);
		
		vm.stopPrank();
	}
	
	
	function testSwapExactTokenForETHRevertWhenContractIsPaused() public approved liquidiyAdded{
		
		vm.prank(owner);
		ammPool.pause();
		
		vm.prank(mike);
		vm.expectRevert(AMMPool__ContractIsPaused.selector);
		ammPool.swapExactTokenForEth(USDCDEPOSITFEE, minimumETHExpected);
		
	}
	
	function testSwapExactTokenForETHPassedWhenContractIsUnPause() public approved liquidiyAdded {
		
		vm.startPrank(owner);
		ammPool.pause();
		
		vm.warp(block.timestamp + 1 days);
		
		ammPool.unPause();
		vm.stopPrank();
		
		vm.startPrank(mike);
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		ammPool.swapExactTokenForEth(USDCDEPOSITFEE, minimumETHExpected);
		vm.stopPrank();
		
	}
	
	
	//________________________
	// 	SwapETHForExactToken
	//________________________
	
	function testSwapETHForExactTokenRevertWhenDepositIsZero() public {
		vm.startPrank(user);
		
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		
		vm.expectRevert(AMMPool__ZeroNotAllowed.selector);
		ammPool.swapETHForExactToken(1e18);
		vm.stopPrank();
	}
	
	function testSwapETHForExactTokenRevertWhenOutPutIsLessThanMinimum(uint256 value) public approved liquidiyAdded {
		
		vm.assume(value > 1000e6 && value < 4000e6 ether);
		
		vm.prank(user);
		
		vm.expectRevert(AMMPool__InvalidOutPut.selector);
		ammPool.swapETHForExactToken{value: ETH_DEPOSIT_FEE}(value);
	}
	
	function testSwapETHForExactTokenEmitEvents() public approved liquidiyAdded {
		
		vm.expectEmit(true, true, false, false);
		emit SwapCompleted(user, ETH_DEPOSIT_FEE, 1e5);
		
		vm.prank(user);
		ammPool.swapETHForExactToken{value: ETH_DEPOSIT_FEE}(1e5);
		
	}
	
	function testSwapETHForExactTokenPassedAndUpdateState() public approved liquidiyAdded {
		
		uint256 initialReserve = ammPool.getEthPoolReserves();
		uint256 initialUsdcReserves = ammPool.getUsdcPoolReserves();
		
		vm.prank(user);
		ammPool.swapETHForExactToken{value: ETH_DEPOSIT_FEE} (1e5);
		
		uint256 outAmout = ammPool.getAmountOut(ETH_DEPOSIT_FEE, initialReserve, initialUsdcReserves);
		uint256  expectedUsdcReserves = initialUsdcReserves - outAmout;
		uint256 newETHReserves = initialReserve + ETH_DEPOSIT_FEE;
		
		assertEq(ammPool.getEthPoolReserves(), newETHReserves);
		 assertEq(ammPool.getUsdcPoolReserves(), expectedUsdcReserves);
		 
	}
	
	function testSwapETHForExactTokenRevertWhenTraferFailed() public {
		USDCBadReceiver usdcBad = new USDCBadReceiver();
		
		AMMPool ampool = new AMMPool(owner, address(usdcBad), protocolAddress, feeRate);
		
		vm.deal(mike, STARTING_USER_BALANCE);
		ERC20(address(usdcBad))._mint(mike, STARTING_USDC_BALANCE);
		
		vm.startPrank(mike);
		
		IERC20(address(usdcBad)).approve(address(ampool), STARTING_USDC_BALANCE);
		
		ampool.addLiquidity{value: ETH_LIQUIDITY_AMOUNT}(USDC_LIQUIDITY_AMOUNT, minimumUsdcExpected);
		
		vm.expectRevert(AMMPool__SwapFailed.selector);
		ampool.swapETHForExactToken{value: ETH_DEPOSIT_FEE} (1e5);
		
		vm.stopPrank();
		
	}
	
	function testSwapETHForExactTokenRevertWhenContractIsPaused() public approved liquidiyAdded {
		vm.prank(owner);
		ammPool.pause();
		
		vm.prank(user);
		vm.expectRevert(AMMPool__ContractIsPaused.selector);
		ammPool.swapETHForExactToken{value: ETH_DEPOSIT_FEE}(minimumUsdcExpected);
		
	}
	
	function testSwapETHForExactTokenExcuteWhenContractIsUnPause() public approved liquidiyAdded {
		
		uint256 minimumUsdc = 1e5;
		
		vm.startPrank(owner);
		ammPool.pause();
		
		vm.warp(block.timestamp + 3 days);
		
		ammPool.unPause();
		
		vm.stopPrank();
		
		vm.startPrank(mike);
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		
		ammPool.swapETHForExactToken{value: ETH_DEPOSIT_FEE}(minimumUsdc);
		
		vm.stopPrank();
		
	}
	
	//________________________
	// ADD LIQUIDITY
	//________________________
	
	function testAddLiquidityRevertWhenETHZero(uint256 value) public approved {
		
		vm.assume( value > 10e6 && value < 50e6);
		
		vm.startPrank(user);
		
		vm.expectRevert(AMMPool__InvalidInput.selector);
		ammPool.addLiquidity{value: 0} (value, minimumETHExpected);
	}
	
	function testAddLiquidityRevertWhenUsdcIsZero() public approved liquidiyAdded{
		vm.prank(user);
		
		vm.expectRevert(AMMPool__InvalidInput.selector);
		ammPool.addLiquidity{value: ETH_DEPOSIT_FEE} (0, minimumUsdcExpected);
	}
	
	function testAddLiquidityRevertIfLiquidityMitedIsZero() public approved liquidiyAdded{
		
		uint256 ethAmount = 316000;
		uint256 usdcAmount = 0.00001e6;
		uint256 minimumUsdc = 1e4;
		
		vm.startPrank(mike);
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		
		vm.expectRevert(AMMPOOL__ZEroLiquidityCantBeMinted.selector);
		ammPool.addLiquidity{value: ethAmount}(usdcAmount, minimumUsdc);
		
		vm.stopPrank();
		
	}
	
	function testAddLiquidityPassedUpdateStateAdEmitEvetUponFistLiqAdd() public approved {
		
		vm.prank(user);
		ammPool.addLiquidity{value: ETH_LIQUIDITY_AMOUNT} (USDC_LIQUIDITY_AMOUNT, minimumETHExpected);
		
		assertEq(ammPool.getEthPoolReserves(), ETH_LIQUIDITY_AMOUNT);
		assertEq(ammPool.getUsdcPoolReserves(), USDC_LIQUIDITY_AMOUNT);
		
	}
	
	function testAddLiquidityRevertWhenOutPutIsLessThanMinimum() public approved liquidiyAdded {
		uint256 minimumExpected = 10000000000e6;
		
		vm.prank(user);
		vm.expectRevert(AMMPool__InvalidOutPut.selector);
		ammPool.addLiquidity{value: ETH_LIQUIDITY_AMOUNT}(USDC_LIQUIDITY_AMOUNT, minimumExpected);
		
	}
	
	function testAddLiquidityPassedUpdatePreviousStateEmitEvents() public approved liquidiyAdded {
		
		console.log("Adding first liquidity:");
		console.logUint(ETH_LIQUIDITY_AMOUNT);
		console.logUint(USDC_LIQUIDITY_AMOUNT);
		
		uint256 initialETHPool = ammPool.getEthPoolReserves();
		uint256 initialUsdcPool = ammPool.getUsdcPoolReserves();
		uint256 initialUserLpBalance = ammPool.getUserLpBalance(user);
		uint256 initialTotalLiquidityShares = ammPool.getTotalLiquidityShare();
			
		uint256 ethLiquidity = 3 ether * initialTotalLiquidityShares / initialETHPool;
		uint256 usdcLiquidity = USDC_LIQUIDITY_AMOUNT * initialTotalLiquidityShares / initialUsdcPool;
		uint256 expectedLiquidityMinted = ethLiquidity < usdcLiquidity ? ethLiquidity: usdcLiquidity;
		
		vm.expectEmit(true, true, false, false);
		emit LiquidityMinted(user, 3 ether, USDC_LIQUIDITY_AMOUNT, expectedLiquidityMinted);
		
		vm.prank(user);
		ammPool.addLiquidity{value: 3 ether}(USDC_LIQUIDITY_AMOUNT, minimumUsdcExpected);
	
		uint256 expectedEthPool = initialETHPool + 3 ether;
		uint256 expectedUsdcPool = initialUsdcPool + USDC_LIQUIDITY_AMOUNT;
		
		assertEq(ammPool.getEthPoolReserves(), expectedEthPool);
		assertEq(ammPool.getUsdcPoolReserves(), expectedUsdcPool);
		assertEq(ammPool.getTotalLiquidityShare(), initialTotalLiquidityShares + expectedLiquidityMinted);
		assertEq(ammPool.getUserLpBalance(user), initialUserLpBalance + expectedLiquidityMinted);
	}
	
	function testAddLiquidtTransferRevert() public {
		
		USDCBadReceiverForAddLiquidity usdcBad = new USDCBadReceiverForAddLiquidity();
		
		AMMPool  ammpool = new AMMPool(owner, address(usdcBad), protocolAddress, feeRate);
		
		ERC20(address(usdcBad))._mint(mike, STARTING_USDC_BALANCE);
		
		uint256  liquidityMinted = ammpool.sqrt(ETH_DEPOSIT_FEE * USDCDEPOSITFEE);
		
		vm.startPrank(mike);
		IERC20(address(usdcBad)).approve(address(ammpool), STARTING_USDC_BALANCE);
		
		vm.expectRevert(abi.encodeWithSelector(AMMPool__LiquidityMintFailed.selector, mike, ETH_DEPOSIT_FEE, USDCDEPOSITFEE, liquidityMinted));
		ammpool.addLiquidity{value: ETH_DEPOSIT_FEE}(USDCDEPOSITFEE, minimumUsdcExpected);
		
		vm.stopPrank();
	}
	
	function testAddLiquidityRevertWhenContractIsPaused() public approved {
		vm.prank(owner);
		ammPool.pause();
		
		vm.prank(user);
		vm.expectRevert(AMMPool__ContractIsPaused.selector);
		ammPool.addLiquidity{value: ETH_DEPOSIT_FEE}(USDCDEPOSITFEE, minimumUsdcExpected);
	
	}
	
	function testAddLiquidityPassedWhenContractIsUnPaused() public approved {
		vm.startPrank(owner);
		ammPool.pause();
		
		vm.warp(block.timestamp + 7 days);
		
		ammPool.unPause();
		
		vm.stopPrank();
		
		vm.prank(user);
		ammPool.addLiquidity{value: ETH_DEPOSIT_FEE}(USDCDEPOSITFEE, minimumUsdcExpected);
		
	}
	
	
	//________________________
	// REMOVELIQUDITY
	//________________________
	
	function testRemoveLiquidityRevertWhenUsdcOutIsLessThanMinimumExpexted() public approved liquidiyAdded{
		uint256 usdcMinimum = 100000e6;
		uint256 lpBurn = 3;
		uint256 ethMinimum = 0.0001 ether;
		
		vm.prank(user);
		vm.expectRevert(AMMPool__InvalidOutPut.selector);
		ammPool.removeLiquidity(lpBurn, usdcMinimum, ethMinimum);
		
	}
	
	function testRemoveLiquidityRevertWhenETHOutIsLessThanMinimumExpected() public approved liquidiyAdded {
		uint256 usdcMinimum = 10e4;
		uint256 lpBurn = 3;
		uint256 ethMinimum = 4 ether;
		
		vm.prank(user);
		vm.expectRevert(AMMPool__InvalidOutPut.selector);
		ammPool.removeLiquidity(lpBurn, usdcMinimum, ethMinimum);
	}
	
	function testRemoveLiquidityRevertWhenRandomUserCallRemoveLiquidity() public approved liquidiyAdded {
		
		address attacker = makeAddr("attacker");
		
		uint256 lpBurn = 2;
		uint256 usdcMinimum = 10e3;
		uint256 ethMinimum = 0.00000001 ether;
		
		vm.prank(attacker);
		vm.expectRevert(AMMPool__InvalidOutPut.selector);
		ammPool.removeLiquidity(lpBurn, usdcMinimum, ethMinimum);
	}
	
	function test_FuzzRemoveLiquidityEmitEvent() public approved liquidiyAdded{
		
		uint256 lpBurn = 1e10;
		uint256 usdcMinimum = 1e3;
		uint256 ethMinimum = 0.000001 ether;
		
		uint256 ethPoolResever = ammPool.getEthPoolReserves();
		uint256 usdcReservePool = ammPool.getUsdcPoolReserves();
		uint256 totalLiquidityShare = ammPool.getTotalLiquidityShare();
		
		uint256 usdcOut = usdcReservePool * lpBurn / totalLiquidityShare;
		uint256 ethOut = ethPoolResever * lpBurn / totalLiquidityShare;
		
		vm.expectEmit(true, true, false, false);
		emit LiquidityRemoved(user, lpBurn, usdcOut, ethOut);
		
		vm.prank(user);
		ammPool.removeLiquidity(lpBurn, usdcMinimum, ethMinimum);
	}
	
	function testRemoveLiquidityPasssedAndUpdateState() public approved liquidiyAdded {
		
		uint256 lpBurn = 2e12;
		uint256 usdcMinimum = 10e4;
		uint256 ethMinimum = 0.000001 ether;
		
		uint256 ethPoolReserves = ammPool.getEthPoolReserves();
		uint256 usdcReservePool = ammPool.getUsdcPoolReserves();
		uint256 totalLiquidityShare = ammPool.getTotalLiquidityShare();
		uint256 userLpBalance = ammPool.getUserLpBalance(user);
		
		uint256 usdcOut = usdcReservePool * lpBurn / totalLiquidityShare;
		uint256 ethOut = ethPoolReserves * lpBurn / totalLiquidityShare;
		
		vm.prank(user);
		ammPool.removeLiquidity(lpBurn, usdcMinimum, ethMinimum);
		
		uint256 expectedUsdcPool = usdcReservePool - usdcOut;
		uint256 expectedEthPool = ethPoolReserves - ethOut;
		uint256 expectedLiquidtyShare = totalLiquidityShare - lpBurn;
		uint256 expectedUserLpBalance = userLpBalance - lpBurn;
		
		assertEq(ammPool.getEthPoolReserves(), expectedEthPool);
		assertEq(ammPool.getUsdcPoolReserves(), expectedUsdcPool);
		assertEq(ammPool.getTotalLiquidityShare(), expectedLiquidtyShare);
		assertEq(ammPool.getUserLpBalance(user), expectedUserLpBalance);
	}
	
	function testRemoveLiquidtyUpdateStateWhenUserRemoveAllLiquidity() public approved liquidiyAdded{
		
		vm.startPrank(mike);
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		ammPool.addLiquidity{value: ETH_LIQUIDITY_AMOUNT}(USDC_LIQUIDITY_AMOUNT, minimumUsdcExpected);
		vm.stopPrank();
		
		uint256 lpBurn = ammPool.getUserLpBalance(user);
		uint256 usdcMinimum = 10e4;
		uint256 ethMinimum = 0.000001 ether;
		
		uint256 ethPoolReserves = ammPool.getEthPoolReserves();
		uint256 usdcReservePool = ammPool.getUsdcPoolReserves();
		uint256 totalLiquidityShare = ammPool.getTotalLiquidityShare();
		uint256 userLpBalance = ammPool.getUserLpBalance(user);
		
		uint256 usdcOut = usdcReservePool * lpBurn / totalLiquidityShare;
		uint256 ethOut = ethPoolReserves * lpBurn / totalLiquidityShare;
		
		vm.prank(user);
		ammPool.removeLiquidity(lpBurn, usdcMinimum, ethMinimum);
		
		uint256 expectedUsdcPool = usdcReservePool - usdcOut;
		uint256 expectedEthPool = ethPoolReserves - ethOut;
		uint256 expectedLiquidtyShare = totalLiquidityShare - lpBurn;
		uint256 expectedUserLpBalance = userLpBalance - lpBurn;
		
		assertEq(ammPool.getEthPoolReserves(), expectedEthPool);
		assertEq(ammPool.getUsdcPoolReserves(), expectedUsdcPool);
		assertEq(ammPool.getTotalLiquidityShare(), expectedLiquidtyShare);
		assertEq(ammPool.getUserLpBalance(user), expectedUserLpBalance);
		assert(ammPool.getIsUser(user) == false);
		assert(ammPool.getIsUser(mike) == true);
	}
	
	function testRemoveLiquidityRevertWhenEthCallFailed() public {
		
		AMMPool ammpool = new AMMPool(
			owner,
			usdc,
			protocolAddress,
			feeRate
		);
		
		ETHBadReceiver badETHReceiver = new ETHBadReceiver();
		
		uint256 lpBurn = 1e10;
		uint256 usdcMinimum = 1e3;
		uint256 ethMinimum = 0.00000001 ether;
		
		ERC20(usdc)._mint(address(badETHReceiver), STARTING_USDC_BALANCE);
		vm.deal(address(badETHReceiver), STARTING_USER_BALANCE);
		
		vm.startPrank(address(badETHReceiver));
		IERC20(usdc).approve(address(ammpool), STARTING_USDC_BALANCE);
		ammpool.addLiquidity{value: ETH_LIQUIDITY_AMOUNT}(USDC_LIQUIDITY_AMOUNT, minimumUsdcExpected);
		
		vm.expectRevert(AMMPool__RemoveLiquidityFailed.selector);
		ammpool.removeLiquidity(lpBurn, usdcMinimum, ethMinimum);
		
		vm.stopPrank();
	}
	
	function testRemoveLiquidityRevertWhenUsdcTransferFails() public {
		
		uint256 lpBurn = 1e10;
		uint256 usdcMinimum = 1e3;
		uint256 ethMinimum = 0.00001 ether;
		
		USDCBadReceiver badUsdc = new USDCBadReceiver();
		
		AMMPool ammpool = new AMMPool(owner, address(badUsdc), protocolAddress, feeRate);
		
		ERC20(address(badUsdc))._mint(mike, STARTING_USDC_BALANCE);
		
		vm.startPrank(mike);
		IERC20(address(badUsdc)).approve(address(ammpool), STARTING_USDC_BALANCE);
		ammpool.addLiquidity{value: ETH_LIQUIDITY_AMOUNT}(USDC_LIQUIDITY_AMOUNT, minimumUsdcExpected);
		
		vm.expectRevert(AMMPool__RemoveLiquidityFailed.selector);
		ammpool.removeLiquidity(lpBurn, usdcMinimum, ethMinimum);
		
		vm.stopPrank();
		
	}
	
	function testRemoveLiquidityRevertWhenContractIsPaused() public approved liquidiyAdded {
		
		uint256 lpBurn = 1e10;
		uint256 usdcMinimum = 1e3;
		uint256 ethMinimum = 0.00000001 ether;
		
		vm.prank(owner);
		ammPool.pause();
		
		vm.prank(user);
		vm.expectRevert(AMMPool__ContractIsPaused.selector);
		ammPool.removeLiquidity(lpBurn, usdcMinimum, ethMinimum);
		
	}
	
	function testRemoveLiquidityPassedWhenContractIsUnlocked() public approved liquidiyAdded {
		
		uint256 lpBurn = 1e10;
		uint256 usdcMinimum = 1e3;
		uint256 ethMinimum = 0.000001 ether;
		
		vm.startPrank(owner);
		ammPool.pause();
		
		vm.warp(block.timestamp + 4321);
		
		ammPool.unPause();
		
		vm.stopPrank();
		
		vm.prank(user);
		ammPool.removeLiquidity(lpBurn, usdcMinimum, ethMinimum);
	}
	
	//________________________
	// _MINT
	//________________________
	
	function testMintRevertWhenToIsAddressZero() public {
		uint256 liquidityMintedValue = 5678;
		
		vm.expectRevert(AMMPool__InvalidAddress.selector);
		vm.prank(address(ammPool));
		ammPool._mint(address(0), liquidityMintedValue);
		
	}
	
	function testMintRevertWhenValueIsZero() public {
		
		vm.prank(address(ammPool));
		vm.expectRevert(AMMPool__InvalidMintValue.selector);
		ammPool._mint(mike, 0);
		
	}
	
	function test_FuzzMintPassedAndUpdateState(uint256 value) public {
		
		vm.assume(value > 10 && value < 30);
		
		vm.prank(address(ammPool));
		ammPool._mint(user, value);
		
		assertEq(ammPool.getIsUser(user), true);
		assertEq(ammPool.getUserLpBalance(user), value);
		
	}
	
	
	//________________________
	// _BURN
	//________________________
	
	function testBurnRevertWhenValueIsZero() public {
		
		vm.prank(address(ammPool));
		vm.expectRevert(AMMPool__ZeroNotAllowed.selector);
		ammPool._burn(0);
		
	}
	
	function test_FuzzBurnRevertWhenAmountIsMoreThanLpBalance(uint256 value) public {
		
		vm.assume(value > 10 && value < 70);
		
		vm.prank(address(ammPool));
		vm.expectRevert(AMMPool__InsufficientLiquidity.selector);
		ammPool._burn(value);
		
	}
	
	function test_FuzzBurnPassedUpdateAllState(uint256 amount) public {
		
		vm.assume(amount > 20 && amount < 80);
		
		vm.startPrank(address(ammPool));
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		ammPool.addLiquidity{value: ETH_LIQUIDITY_AMOUNT}(USDC_LIQUIDITY_AMOUNT, minimumUsdcExpected);
		
		uint256 initialLpBalance = ammPool.getUserLpBalance(address(ammPool));
		
		ammPool._burn(amount);
		
		vm.stopPrank();
		
		uint256 expectedLpBalance = initialLpBalance - amount;
		
		assertEq(ammPool.getIsUser(address(ammPool)), true);
		assertEq(ammPool.getUserLpBalance(address(ammPool)), expectedLpBalance);
	}
	
	function test_FuzzBurnPassedAndUpdateStateWhenUserqWithdrawlAllLpBalance() public {
		
		vm.startPrank(address(ammPool));
		
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		ammPool.addLiquidity{value: ETH_LIQUIDITY_AMOUNT}(USDC_LIQUIDITY_AMOUNT, minimumUsdcExpected);
		
		uint256 initialLpBalance = ammPool.getUserLpBalance(address(ammPool));
		
		ammPool._burn(initialLpBalance);
		
		vm.stopPrank();
		
		assertEq(ammPool.getUserLpBalance(address(ammPool)), 0);
		assert(ammPool.getIsUser(address(ammPool)) == false);
	}
	
	//________________________
	// QuoteAddLiquidity
	//________________________
	
	function test_FuzzQuoteAddLiquidityReturnZeroWhenPoolIsEmpty(uint256 value) public view{
		
		vm.assume(value > 10 && value < 50);
		
		uint256 expectedReturn = ammPool.quoteAddLiquidity(value);
		
		assertEq(expectedReturn, 0);
	}
	
	function testQuoteReturnRequiredValue(uint256 value) public approved liquidiyAdded{
		
		vm.assume(value > 40 && value < 90);
		
		uint256 expectedReturn = ammPool.quoteAddLiquidity(value);
		
		uint256 ethPoolReserves = ammPool.getEthPoolReserves();
		uint256 usdcPoolReserve = ammPool.getUsdcPoolReserves();
		
		uint256 returnedValue = ethPoolReserves * value / usdcPoolReserve;
		
		assertEq(expectedReturn, returnedValue);
		
	}
	
	
	//________________________
	// QuoteRemoveLiquidity
	//________________________ 
	
	function testQuoteRemoveLiquidityReturnValue(uint256 usdcOut, uint256 ethOut) public approved liquidiyAdded {
		
		(usdcOut, ethOut) = ammPool.quoteRemoveLiquidity(user);
		
		uint256 totalLiquidityShare = ammPool.getTotalLiquidityShare();
		uint256 ethPoolReserves = ammPool.getEthPoolReserves();
		uint256 usdcPoolReserve = ammPool.getUsdcPoolReserves();
		uint256 lpBalanceUser = ammPool.getUserLpBalance(user);
		
		uint256 expectedUsdcOut = lpBalanceUser * usdcPoolReserve / totalLiquidityShare;
		uint256 expectedETHOut = lpBalanceUser * ethPoolReserves / totalLiquidityShare;
		
		 assertEq(usdcOut, expectedUsdcOut);
		 assertEq(ethOut, expectedETHOut);
		
	}
	

	//________________________
	// UpdateReserves
	//________________________
	
	function testUpdateReservesUpdateRequiredState() public approved liquidiyAdded {
		
		uint256 usdc2 = 190e6;
		
		uint256 usdcBalance = IERC20(usdc).balanceOf(address(ammPool));
		uint256 ethBalance = address(ammPool).balance;
		
		vm.startPrank(mike);
		IERC20(usdc).approve(address(ammPool), STARTING_USDC_BALANCE);
		ammPool.addLiquidity{value: 5 ether}(usdc2, minimumUsdcExpected);
		vm.stopPrank();
		
		vm.prank(owner);
		ammPool.updateReserves();
		
		uint256 expectedEthBalance = ethBalance + 5 ether;
		uint256 expectedUsdcBalance = usdcBalance + usdc2;
		
		assertEq(ammPool.getEthPoolReserves(), expectedEthBalance);
		assertEq(ammPool.getUsdcPoolReserves(), expectedUsdcBalance);
		
	}
	
	
	//________________________
	// GetAmountOut
	//________________________
	
	
	function testGetAmountIutRevertWhenOutPutAmountIsero() public {
		
		uint256 inputAmount = 0;
		uint256 inputReserve = 1 ether;
		uint256 outPutReserve = 100e6;
		
		vm.prank(address(ammPool));
		vm.expectRevert(AMMPool__InvalidInput.selector);
		ammPool.getAmountOut(inputAmount, inputReserve, outPutReserve);
		
	}
	
	function testGetAmountOutRevertWhenInputReserveIsZero() public {
		
		uint256 inputAmount = 1 ether;
		uint256 inputReserve = 0;
		uint256 outPutReserve = 100e6;
		
		vm.prank(owner);
		vm.expectRevert(AMMPool__ZeroNotAllowed.selector);
		ammPool.getAmountOut(inputAmount, inputReserve, outPutReserve);
	}
	
	function testGetAmountOutRevertWhenOutPutRserveIsZero() public {
		
		uint256 inputAmount = 500e6;
		uint256 inputReserve = USDCDEPOSITFEE;
		uint256 outPutReserve = 0;
		
		vm.prank(address(ammPool));
		vm.expectRevert(AMMPool__ZeroNotAllowed.selector);
		ammPool.getAmountOut(inputAmount, inputReserve, outPutReserve);
		
	}
	
	function testGetAmountOutReturnsWhenInputAmountIsUsdc() public approved liquidiyAdded{
		
		uint256 inputAmount = USDCDEPOSITFEE;
		uint256 inputReserve = ammPool.getUsdcPoolReserves(); 
		uint256 outPutReserve = ammPool.getEthPoolReserves();
		
		uint256 effectiveInputAmount = inputAmount * (BASIS_POINT - feeRate) / BASIS_POINT;
		
		uint256 expectedNumerator = effectiveInputAmount * outPutReserve;
		uint256 expectedDenomirator = effectiveInputAmount + inputReserve;
		
		uint256 returnValue = expectedNumerator / expectedDenomirator;
		
		 uint256 returnOutPut = ammPool.getAmountOut(inputAmount, inputReserve, outPutReserve);
		
		assertEq(returnOutPut, returnValue);
		
	}
	
	function testGetAmountOutReturnsWhenEthIsInput() public approved liquidiyAdded {
		
		uint256 inputAmount = ETH_DEPOSIT_FEE;
		uint256 inputReserve = ammPool.getEthPoolReserves();
		uint256 outPutReserve = ammPool.getUsdcPoolReserves();
		
		uint256 effectiveInput = inputAmount * (BASIS_POINT - feeRate) / BASIS_POINT;
		
		uint256 numerator = effectiveInput * outPutReserve;
		uint256 denomirator = effectiveInput + inputReserve;
		
		uint256 returnValue = numerator / denomirator;
		
		uint256 returnedOutPut = ammPool.getAmountOut(inputAmount, inputReserve, outPutReserve);
		
		assertEq(returnValue, returnedOutPut);
		
	}
	
	
	//________________________
	// GetAmountIn
	//________________________
	
	function testGetAmountInRevertWhenOutPutValueIsZero() public {
		
		uint256 outputAmount = 0;
		uint256 outputReserve = USDCDEPOSITFEE;
		uint256 inputReserve = ETH_DEPOSIT_FEE;
		
		vm.expectRevert(AMMPool__InvalidOutPut.selector);
		ammPool.getAmountIn(outputAmount, outputReserve, inputReserve);
	}
	
	function testGetAmountInRevertWhenOutReserveValueIsZero() public {
		
		uint256 outputAmount = 1 ether;
		uint256 outputReserve = 0;
		uint256 inputReserve = USDCDEPOSITFEE;
		
		vm.expectRevert(AMMPool__ZeroNotAllowed.selector);
		ammPool.getAmountIn(outputAmount, outputReserve, inputReserve);
	}
	
	function testGetAmountInRevertWhenInputReseverValueIsZero() public {
		
		uint256 outputAmount = USDCDEPOSITFEE;
		uint256 outputReserve = USDC_LIQUIDITY_AMOUNT;
		uint256 inputReserve = 0;
		
		vm.expectRevert(AMMPool__ZeroNotAllowed.selector);
		ammPool.getAmountIn(outputAmount, outputReserve, inputReserve);
		
	}
	
	function testGetAmountInReturnsValues() public approved liquidiyAdded {
		
		uint256 outputAmount = USDCDEPOSITFEE;
		uint256 outputReserve = USDC_LIQUIDITY_AMOUNT;
		uint256 inputReserve = ETH_DEPOSIT_FEE;
		
		uint256 numerator = outputAmount * outputReserve;
		uint256 denomirator = inputReserve - outputAmount;
		
		uint256 inputAmountBeforeFee = numerator / denomirator;
		
		uint256 inputAmount = inputAmountBeforeFee * BASIS_POINT / (BASIS_POINT - feeRate);
		
		uint256 returnedInput = ammPool.getAmountIn(outputAmount, outputReserve, inputReserve);
		
		assertEq(returnedInput, inputAmount);
	}
	
	
}