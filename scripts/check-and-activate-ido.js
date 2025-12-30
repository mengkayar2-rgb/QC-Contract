const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("Checking IDOs with:", deployer.address);

  // New IDO Factory
  const IDO_FACTORY = "0x08CE05Ea572d72c2E221DE63bD2f31b550E3Cd88";
  const QUICK_TOKEN = "0x6d42eFC8B2EC16cC61B47BfC2ABb38D570Faabb5";

  const factory = await hre.ethers.getContractAt([
    "function getAllIDOs() view returns (tuple(address,address,address,string,uint256,uint256,uint256,uint256,uint8,uint256,bool)[])",
    "function getTotalIDOs() view returns (uint256)"
  ], IDO_FACTORY);

  const totalIDOs = await factory.getTotalIDOs();
  console.log("\nTotal IDOs:", totalIDOs.toString());

  if (totalIDOs === 0n) {
    console.log("No IDOs found!");
    return;
  }

  const allIDOs = await factory.getAllIDOs();
  console.log("\n=== All IDO Pools ===\n");

  for (let i = 0; i < allIDOs.length; i++) {
    const ido = allIDOs[i];
    const poolAddress = ido[0];
    const saleToken = ido[1];
    const name = ido[3];

    console.log(`IDO #${i + 1}: ${name}`);
    console.log(`  Pool: ${poolAddress}`);
    console.log(`  Sale Token: ${saleToken}`);

    // Get pool details
    const pool = await hre.ethers.getContractAt([
      "function status() view returns (uint8)",
      "function tokensForSale() view returns (uint256)",
      "function startTime() view returns (uint256)",
      "function endTime() view returns (uint256)",
      "function owner() view returns (address)",
      "function activate() external"
    ], poolAddress);

    const status = await pool.status();
    const tokensForSale = await pool.tokensForSale();
    const startTime = await pool.startTime();
    const endTime = await pool.endTime();
    const owner = await pool.owner();

    const statusNames = ["PENDING", "ACTIVE", "FINALIZED", "CANCELLED"];
    console.log(`  Status: ${statusNames[Number(status)]}`);
    console.log(`  Tokens For Sale: ${hre.ethers.formatEther(tokensForSale)}`);
    console.log(`  Start: ${new Date(Number(startTime) * 1000).toLocaleString()}`);
    console.log(`  End: ${new Date(Number(endTime) * 1000).toLocaleString()}`);
    console.log(`  Owner: ${owner}`);

    // Check token balance
    const token = await hre.ethers.getContractAt([
      "function balanceOf(address) view returns (uint256)",
      "function transfer(address,uint256) returns (bool)"
    ], saleToken);

    const poolBalance = await token.balanceOf(poolAddress);
    console.log(`  Pool Token Balance: ${hre.ethers.formatEther(poolBalance)}`);

    // If PENDING and owner is deployer, try to activate
    if (status === 0n && owner.toLowerCase() === deployer.address.toLowerCase()) {
      console.log("\n  ⚠️ Pool is PENDING and you are the owner!");
      
      if (poolBalance < tokensForSale) {
        const needed = tokensForSale - poolBalance;
        console.log(`  Need to deposit: ${hre.ethers.formatEther(needed)} tokens`);
        
        const deployerBalance = await token.balanceOf(deployer.address);
        console.log(`  Your balance: ${hre.ethers.formatEther(deployerBalance)}`);
        
        if (deployerBalance >= needed) {
          console.log("\n  📤 Depositing tokens...");
          const tx1 = await token.transfer(poolAddress, needed, { gasLimit: 100000 });
          console.log(`  Tx: ${tx1.hash}`);
          await tx1.wait();
          console.log("  ✅ Tokens deposited!");
        } else {
          console.log("  ❌ Not enough tokens to deposit!");
          continue;
        }
      }

      console.log("\n  🚀 Activating pool...");
      try {
        const tx2 = await pool.activate({ gasLimit: 200000 });
        console.log(`  Tx: ${tx2.hash}`);
        await tx2.wait();
        console.log("  ✅ Pool activated!");
      } catch (error) {
        console.log(`  ❌ Error: ${error.message}`);
      }
    }

    console.log("");
  }
}

main().catch(console.error);
