require("@nomicfoundation/hardhat-toolbox");
require("dotenv").config();

module.exports = {
  solidity: {
    compilers: [
      {
        version: "0.5.16",
        settings: {
          optimizer: { enabled: true, runs: 999999 }
        }
      },
      {
        version: "0.6.6",
        settings: {
          optimizer: { enabled: true, runs: 999999 }
        }
      },
      {
        version: "0.8.19",
        settings: {
          optimizer: { enabled: true, runs: 200 },
          viaIR: true
        }
      },
      {
        version: "0.8.20",
        settings: {
          optimizer: { enabled: true, runs: 200 },
          viaIR: true
        }
      }
    ]
  },
  networks: {
    monadMainnet: {
      url: process.env.MONAD_RPC || "https://rpc.monad.xyz",
      chainId: 143,
      accounts: process.env.PRIVATE_KEY ? [process.env.PRIVATE_KEY] : [],
      gasPrice: 100000000000, // 100 gwei - Monad requires high gas
      gasMultiplier: 1.2,
      timeout: 120000
    },
    // Fallback dengan auto gas price
    monadMainnetAuto: {
      url: process.env.MONAD_RPC || "https://rpc.monad.xyz",
      chainId: 143,
      accounts: process.env.PRIVATE_KEY ? [process.env.PRIVATE_KEY] : [],
      gasPrice: "auto",
      gasMultiplier: 1.2,
      timeout: 120000
    }
  },
  sourcify: {
    enabled: true
  }
};
