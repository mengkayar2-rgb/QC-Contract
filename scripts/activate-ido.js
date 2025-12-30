const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("Activating IDO with:", deployer.address);

  // IDO Pool yang baru dibuat
  const IDO_POOL = "0x3463DE2B8186a4bF7d128E6C0c823A3739F86C3c";
  const QUICK_TOKEN = "0x6d42eFC8B2EC16cC61B47BfC2ABb38D570Faabb5";

  const pool = await hre.ethers.getContractAt([
    "function name() view returns (string)",
    "function status() view returns (uint8)",
    "function tokensForSale() view returns (uint256)",
    "function saleToken() view returns (address)",
    "function owner() view returns (address)",
    "function startTime() view returns (uint256)",
    "function endTime() view returns (uint256)",
    "function activate() external"
  ], IDO_POOL);

  const token = await hre.ethers.getContractAt([
    "function balanceOf(address) view returns (uint256)",
    "function transfer(address,uint256) returns (bool)",
    "function approve(address,uint256) returns (bool)"
  ], QUICK_TOKEN);

  // Check pool info
  const name = await pool.name();
  const status = await pool.status();
  const tokensForSale = await pool.tokensForSale();
  const owner = await pool.owner();
  const startTime = await pool.startTime();
  const endTime = await pool.endTime();

  console.log("\n=== IDO Pool Info ===");
  console.log("Name:", name);
  console.log("Status:", status, "(0=PENDING, 1=ACTIVE, 2=FINALIZED, 3=CANCELLED)");
  console.log("Tokens For Sale:", hre.ethers.formatEther(tokensForSale));
  console.log("Owner:", owner);
  console.log("Start:", new Date(Number(startTime) * 1000).toLocaleString());
  console.log("End:", new Date(Number(endTime) * 1000).toLocaleString());

  // Check token balance in pool
  const poolBalance = await token.balanceOf(IDO_POOL);
  console.log("\nPool Token Balance:", hre.ethers.formatEther(poolBalance));
  console.log("Required:", hre.ethers.formatEther(tokensForSale));

  if (poolBalance < tokensForSale) {
    console.log("\n⚠️ Pool needs more tokens!");
    const needed = tokensForSale - poolBalance;
    console.log("Need to deposit:", hre.ethers.formatEther(needed), "tokens");

    // Check deployer balance
    const deployerBalance = await token.balanceOf(deployer.address);
    console.log("Deployer balance:", hre.ethers.formatEther(deployerBalance));

    if (deployerBalance >= needed) {
      console.log("\n📤 Depositing tokens to pool...");
      const tx = await token.transfer(IDO_POOL, needed, { gasLimit: 100000 });
      console.log("Tx:", tx.hash);
      await tx.wait();
      console.log("✅ Tokens deposited!");
    } else {
      console.log("❌ Not enough tokens to deposit!");
      return;
    }
  }

  // Activate pool
  if (status === 0n) {
    console.log("\n🚀 Activating IDO Pool...");
    try {
      const tx = await pool.activate({ gasLimit: 200000 });
      console.log("Tx:", tx.hash);
      await tx.wait();
      console.log("✅ IDO Pool Activated!");

      const newStatus = await pool.status();
      console.log("New Status:", newStatus, "(should be 1=ACTIVE)");
    } catch (error) {
      console.error("❌ Error activating:", error.message);
    }
  } else {
    console.log("\n⚠️ Pool already activated or finalized");
  }
}

main().catch(console.error);
