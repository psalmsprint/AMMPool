# AMMPool – Uniswap V1 Style AMM

A simplified **Automated Market Maker (AMM)** inspired by Uniswap V1, built in Solidity and tested with Foundry. This project demonstrates liquidity provision, swaps, and LP token mechanics with careful attention to edge cases and error handling.

---

## Features

- **Liquidity Provision**  
  Users can add ETH and USDC to the pool and receive LP tokens representing their share. First liquidity sets the initial price.

- **Token Swaps**  
  Swap ETH for USDC (or vice versa) using a constant product formula. Includes **fee handling** that stays in the pool, benefiting LPs over time.

- **Liquidity Removal Quote**  
  Users can query how much ETH/USDC they would get back before withdrawing.

- **Robust Error Handling**  
  - `AMMPool__SwapFailed` → triggered if token transfer fails during a swap.  
  - `AMMPool__LiquidityMintFailed` → triggered if transferFrom fails during liquidity provision.  
  - `AMMPOOL__ZEroLiquidityCantBeMinted` → prevents minting 0 LP tokens.  
  - `AMMPool__InvalidOutPut` → prevents slippage beyond minimum expected.

---

## Testing Strategy

- **Foundry** is used for tests.  
- Edge cases include:  
  - Minimum liquidity minted → revert if 0.  
  - Failed token transfers → simulated with “bad” ERC20 mocks.  
  - Rounding and precision checks on small liquidity amounts.

- **Token Mocks for Testing**:  
  - `USDCBadReceiver` → simulates failures in `transfer` and `transferFrom` for revert testing.  

---

## Usage

1. Deploy **AMMPool** with the ETH and USDC token addresses.  
2. Users approve USDC and add liquidity via `addLiquidity()`.  
3. Swap ETH for USDC via `swapETHForExactToken()`.  
4. Query removal using `quoteRemoveLiquidity()`.

---

## Notes

- Fees are **never removed** from reserves; they accumulate and increase the pool’s value, benefiting LPs.  
- Internal functions may be temporarily made public for testing but should be reverted before production.  
- Designed for educational and testing purposes — **not audited for production use**.  

---

## Future Improvements

- Add ERC20-ETH pair swaps in both directions.  
- Add governance or protocol fee mechanism (optional).  
- Upgradeable proxy support for live deployment.  

