const hre = require("hardhat");

/**
 * Emergency Withdraw dari MultiPoolStaking
 * 
 * PERINGATAN: Emergency withdraw akan menghilangkan semua pending rewards!
 * Gunakan hanya jika benar-benar diperlukan.
 * 
 * Contract: 0xf9970CaEDa74C8372BdA4E7f8831E362A972fCe7
 */

const MULTIPOOL_STAKING = "0xf9970CaEDa74C8372BdA4E7f8831E362A972fCe7";
const POOL_ID = 0; // Pool ID untuk gMONIC staking

async function main() {
  const [signer] = await hre.ethers.getSigners();
  
  console.log("=".repeat(60));
  console.log("⚠️  EMERGENCY WITHDRAW - MultiPoolStaking");
  console.log("=".repeat(60));
  console.log("\n📋 Info:");
  console.log("   Wallet:", signer.address);
  console.log("   Contract:", MULTIPOOL_STAKING);
  console.log("   Pool ID:", POOL_ID);
  
  const staking = await hre.ethers.getContractAt("MultiPoolStaking", MULTIPOOL_STAKING);
  
  // Check user info
  const userInfo = await staking.getUserInfoExtended(POOL_ID, signer.address);
  const stakedAmount = userInfo[0];
  const pendingReward = await staking.pendingReward(POOL_ID, signer.address);
  
  console.log("\n📊 Your Position:");
  console.log("   Staked:", hre.ethers.formatEther(stakedAmount), "gMONIC");
  console.log("   Pending Reward:", hre.ethers.formatEther(pendingReward), "gMONIC");
  console.log("   Can Withdraw:", userInfo[3] ? "Yes" : "No (locked)");
  
  if (stakedAmount === 0n) {
    console.log("\n❌ No stake found. Nothing to withdraw.");
    return;
  }
  
  console.log("\n⚠️  WARNING: Emergency withdraw will FORFEIT all pending rewards!");
  console.log("   You will lose:", hre.ethers.formatEther(pendingReward), "gMONIC rewards");
  
  // Execute emergency withdraw
  console.log("\n⏳ Executing emergency withdraw...");
  
  const tx = await staking.emergencyWithdraw(POOL_ID);
  console.log("   TX Hash:", tx.hash);
  
  const receipt = await tx.wait();
  console.log("   Status:", receipt.status === 1 ? "✅ Success" : "❌ Failed");
  
  // Check balance after
  const newUserInfo = await staking.getUserInfoExtended(POOL_ID, signer.address);
  console.log("\n📊 After Emergency Withdraw:");
  console.log("   Staked:", hre.ethers.formatEther(newUserInfo[0]), "gMONIC");
  console.log("   Withdrawn:", hre.ethers.formatEther(stakedAmount), "gMONIC");
  
  console.log("\n" + "=".repeat(60));
  console.log("✅ Emergency withdraw completed!");
  console.log("=".repeat(60));
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Error:", error);
    process.exit(1);
  });
