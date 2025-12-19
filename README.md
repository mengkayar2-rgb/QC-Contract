# QuickSwap DEX - Monad Mainnet

QuickSwap V2 fork dengan fee 0.5% untuk Monad Mainnet.

## 🚀 Quick Start

```bash
# 1. Add Monad to MetaMask
Network: Monad Mainnet
RPC: https://rpc.monad.xyz
Chain ID: 143
Symbol: MON
Explorer: https://monadscan.com

# 2. Get MON tokens
# 3. Visit frontend: https://quickswap-monad.vercel.app (deploy sendiri)
```

## 📋 Deployed Contracts (Monad Mainnet - Chain ID: 143)

| Contract | Address |
|----------|---------|
| Factory | `0x5D36Bfea5074456d383e47F5b4df12186eD6e858` |
| Router | `0xa45cc7A52C5179BD24076994Ef253Eb1FB1A9929` |
| QUICK Token | `0x6d42eFC8B2EC16cC61B47BfC2ABb38D570Faabb5` |
| MasterChef | `0x1CF67a6Ac3E049E78E6BC22642126C6AB8511d03` |
| WMON | `0x3bd359C1119dA7Da1D913D1C4D2B7c461115433A` |

**Init Code Hash:** `0xc5046c562153e8288204e770fc7fec0968c4fb899ad6d483cec04005fa165600`

## 💰 Fee Structure
- **Total Fee:** 0.5%
- **LP Fee:** 0.4% (ke liquidity providers)
- **Protocol Fee:** 0.1% (ke fee wallet)
- **Fee Wallet:** `0x6e28299f60ffA113389FFe096e6Eaf9357FC9d29`

## 🌐 RPC Endpoints
- https://rpc.monad.xyz (primary)
- https://rpc4.monad.xyz
- https://monad-mainnet.drpc.org

## 🛠️ Development Setup

```bash
cd quickswap-contracts
npm install
cp .env.example .env
# Edit .env dengan private key Anda
```

## 📦 Commands

```bash
# Compile contracts
npm run compile

# Deploy to Monad
npm run deploy

# Run comprehensive tests
npx hardhat run scripts/comprehensive-test.js --network monadMainnet

# Test swap
npm run test-swap
```

## 📁 Project Structure

```
quickswap-contracts/     # Smart contracts (Hardhat)
quickswap-subgraph/      # The Graph subgraph
quickswap-frontend/      # React frontend (Vite)
```

## 🔧 Contract Verification

Flattened contracts tersedia di `flattened/`:
- `UniswapV2Factory_flat.sol` - Solidity 0.5.16
- `UniswapV2Router02_flat.sol` - Solidity 0.6.6
- `QuickToken_flat.sol` - Solidity 0.6.6
- `MasterChef_flat.sol` - Solidity 0.6.6

Compiler settings: Optimizer enabled, 999999 runs

## 📊 Subgraph

```bash
cd quickswap-subgraph
npm install
goldsky login
npm run codegen && npm run build
npm run deploy:goldsky
```

## 🖥️ Frontend

```bash
cd quickswap-frontend
npm install
npm run dev      # Development
npm run build    # Production
vercel --prod    # Deploy to Vercel
```

## 📝 Fee Modification Details

Fee diubah di 3 tempat:
1. `UniswapV2Pair.sol` - swap function (995 instead of 997)
2. `UniswapV2Pair.sol` - _mintFee function (1/5 protocol share)
3. `UniswapV2Router02.sol` - getAmountOut/getAmountIn (995 instead of 997)
