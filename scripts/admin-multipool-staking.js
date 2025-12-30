const hre = require("hardhat");

/**
 * Admin Functions untuk MultiPoolStaking (Contract Lama)
 * 
 * Contract: 0xCaBD950b06Ddf1575F7Ca2D1bc47C2325Fb8DD43
 * gMONIC Stake: 0xE60F34d23A15B3bB21a60Db26955002F18ef7777
 */

const MULTIPOOL_STAKING = "0xCaBD950b06Ddf1575F7Ca2D1bc47C2325Fb8DD43";
const GMONIC_STAKE = "0xE60F34d23A15B3bB21a60Db26955002F18ef7777";

// ============ KONFIGURASI ============
// Pilih action: "check" atau "emergencyWithdrawAll"
const ACTION = "check";
const POOL_ID = 0;
// =====================================

async function main() {
  const [signer] = await hre.ethers.getSigners();
  
  console.log("=".repeat(60));
  console.log("🔧 MultiPoolStaking Admin Panel (Contract Lama)");
  console.log("=".repeat(60));
  console.log("\n📋 Info:");
  console.log("   Signer:", signer.address);
  console.log("   Contract:", MULTIPOOL_STAKING);
  console.log("   Action:", ACTION);
  
  const staking = await hre.ethers.getContractAt("MultiPoolStaking", MULTIPOOL_STAKING);
  
  // Check owner
  const owner = await staking.owner();
  console.log("   Owner:", owner);
  
  if (owner.toLowerCase() !== signer.address.toLowerCase()) {
    console.log("\n❌ ERROR: You are not the owner!");
    console.log("   Required:", owner);
    console.log("   Current:", signer.address);
    return;
  }
  
  console.log("   ✅ You are the owner!");

  // ============ CHECK ============
  if (ACTION === "check") {
    console.log("\n📊 Contract Status:");
    
    const poolLength = await staking.poolLength();
    console.log("   Pool Count:", poolLength.toString());
    
    // Check gMONIC balance in contract
    const gmonicToken = await hre.ethers.getContractAt("@openzeppelin/contracts/token/ERC20/IERC20.sol:IERC20", GMONIC_STAKE);
    const gmonicBalance = await gmonicToken.balanceOf(MULTIPOOL_STAKING);
    console.log("\n   gMONIC Balance in Contract:", hre.ethers.formatEther(gmonicBalance));
    
    // Check each pool
    for (let i = 0; i < poolLength; i++) {
      const poolInfo = await staking.poolInfo(i);
      console.log(`\n   Pool ${i}:`);
      console.log("      Staking Token:", poolInfo.stakingToken);
      console.log("      Total Staked:", hre.ethers.formatEther(poolInfo.totalStaked));
      console.log("      Alloc Point:", poolInfo.allocPoint.toString());
    }
    
    console.log("\n" + "=".repeat(60));
    console.log("📝 Untuk withdraw, set ACTION = 'emergencyWithdrawAll'");
    return;
  }

  // ============ EMERGENCY WITHDRAW ALL ============
  if (ACTION === "emergencyWithdrawAll") {
    console.log("\n⚠️  DANGER: Executing emergencyWithdrawAll...");
    console.log("   Pool ID:", POOL_ID);
    
    // Check pool info first
    const poolInfo = await staking.poolInfo(POOL_ID);
    console.log("   Total Staked:", hre.ethers.formatEther(poolInfo.totalStaked));
    
    if (poolInfo.totalStaked === 0n) {
      console.log("   ❌ No tokens in pool to withdraw!");
      return;
    }
    
    console.log("\n   ⚠️  Proceeding in 3 seconds...");
    await new Promise(r => setTimeout(r, 3000));
    
    const tx = await staking.emergencyWithdrawAll(POOL_ID);
    console.log("   TX Hash:", tx.hash);
    await tx.wait();
    console.log("   ✅ Emergency withdraw all completed!");
    
    // Verify
    const newPoolInfo = await staking.poolInfo(POOL_ID);
    console.log("   New Total Staked:", hre.ethers.formatEther(newPoolInfo.totalStaked));
    return;
  }

  console.log("\n❌ Unknown action:", ACTION);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Error:", error);
    process.exit(1);
  });
