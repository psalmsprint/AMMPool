# AMMPool – Uniswap V1 Style Automated Market Maker

A simple **Automated Market Maker (AMM)** inspired by Uniswap V1, built in Solidity and tested with Foundry. This project demonstrates liquidity provision, token swaps, LP token mechanics, and error handling in a constant-product pool.

---

## Features

- **Liquidity Provision**  
  Users can deposit ETH and USDC to mint LP tokens representing their share of the pool. The first liquidity sets the initial price.

- **Token Swaps**  
  Swap ETH for USDC using a constant-product formula. Swap fees remain in the pool, benefiting liquidity providers.

- **Liquidity Removal Quote**  
  Users can query the ETH/USDC they would receive before removing liquidity.

- **Error Handling**  
  - `AMMPool__SwapFailed` → triggered if token transfer fails during a swap.  
  - `AMMPool__LiquidityMintFailed` → triggered if `transferFrom` fails during liquidity provision.  
  - `AMMPOOL__ZEroLiquidityCantBeMinted` → prevents minting zero LP tokens.  
  - `AMMPool__InvalidOutPut` → prevents slippage beyond minimum expected.

---

## Testing

- Built using **Foundry**.  
- Edge cases covered:  
  - Minimum liquidity minted → reverts if zero.  
  - Failed token transfers → simulated with “bad” ERC20 mocks.  
  - Rounding and precision on very small liquidity amounts.  

- **Bad ERC20 Mocks**:  
  - `USDCBadReceiver` → simulates failures in `transfer` and `transferFrom` to test reverts.

---

## Usage

1. Deploy **AMMPool** with ETH and USDC addresses.  
2. Approve USDC and add liquidity via `addLiquidity()`.  
3. Swap ETH for USDC with `swapETHForExactToken()`.  
4. Query potential withdrawal amounts via `quoteRemoveLiquidity()`.

---

## Security

- Inherits **OpenZeppelin ReentrancyGuard** to prevent reentrancy attacks.  
- Other custom checks include:
  - Zero liquidity prevention
  - Swap failure handling
  - Minimum output slippage checks

---

## Notes

- Fees accumulate in reserves and are never removed — increasing the value for LPs.  
- Internal functions may be temporarily made public for testing but should be reverted before production.  
- Educational project — **not audited for production use**.

---

## Future Improvements

- Enable bidirectional ETH-USDC swaps.  
- Optional protocol fee mechanism.  
- Upgradeable proxy support.
