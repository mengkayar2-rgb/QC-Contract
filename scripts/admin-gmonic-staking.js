const hre = require("hardhat");

/**
 * Admin Functions untuk GmonicStaking
 * 
 * Contract: 0xCaBD950b06Ddf1575F7Ca2D1bc47C2325Fb8DD43
 * Admin: 0xD0182EB7139dB53194A143a0D64F4B445bfd83bA
 * 
 * FUNGSI YANG TERSEDIA:
 * 1. adminSweep(token, amount) - Sweep any ERC20 token
 * 2. emergencyWithdrawAll(poolId) - Withdraw ALL staked tokens dari pool
 * 
 * CARA PAKAI:
 * - Untuk sweep token: set ACTION = "sweep"
 * - Untuk emergency withdraw all: set ACTION = "emergencyWithdrawAll"
 */

const GMONIC_STAKING = "0xe7f84191172D345fE14D332effe1e52dc62F5991";
const GMONIC_STAKE = "0xE60F34d23A15B3bB21a60Db26955002F18ef7777";
const GMONIC_REWARD = "0x8002f04f9BDAE352eA3155B8Da985319c225dc75";

// ============ KONFIGURASI ============
// Pilih action: "sweep" atau "emergencyWithdrawAll" atau "check"
const ACTION = "check";

// Untuk sweep - token yang akan di-sweep dan jumlahnya
const SWEEP_TOKEN = GMONIC_STAKE; // Ganti dengan token yang ingin di-sweep
const SWEEP_AMOUNT = hre.ethers.parseEther("100"); // Jumlah yang ingin di-sweep

// Untuk emergencyWithdrawAll - pool ID
const POOL_ID = 0;
// =====================================

async function main() {
  const [signer] = await hre.ethers.getSigners();
  
  console.log("=".repeat(60));
  console.log("🔧 GmonicStaking Admin Panel");
  console.log("=".repeat(60));
  console.log("\n📋 Info:");
  console.log("   Signer:", signer.address);
  console.log("   Contract:", GMONIC_STAKING);
  console.log("   Action:", ACTION);
  
  const staking = await hre.ethers.getContractAt("GmonicStaking", GMONIC_STAKING);
  
  // Check owner
  const owner = await staking.owner();
  console.log("   Owner:", owner);
  
  if (owner.toLowerCase() !== signer.address.toLowerCase()) {
    console.log("\n❌ ERROR: You are not the owner!");
    console.log("   Required:", owner);
    console.log("   Current:", signer.address);
    console.log("\n💡 Jalankan script ini dengan wallet admin.");
    return;
  }
  
  console.log("   ✅ You are the owner!");

  // ============ CHECK ============
  if (ACTION === "check") {
    console.log("\n📊 Contract Status:");
    
    const poolLength = await staking.poolLength();
    console.log("   Pool Count:", poolLength.toString());
    
    if (poolLength > 0n) {
      const poolInfo = await staking.poolInfo(0);
      console.log("\n   Pool 0:");
      console.log("      Staking Token:", poolInfo.stakingToken);
      console.log("      Total Staked:", hre.ethers.formatEther(poolInfo.totalStaked), "gMONIC");
      console.log("      Reward/Second:", hre.ethers.formatEther(poolInfo.rewardPerSecond), "gMONIC");
      console.log("      Is Active:", poolInfo.isActive);
    }
    
    // Check balances
    const stakeToken = await hre.ethers.getContractAt("@openzeppelin/contracts/token/ERC20/IERC20.sol:IERC20", GMONIC_STAKE);
    const rewardToken = await hre.ethers.getContractAt("@openzeppelin/contracts/token/ERC20/IERC20.sol:IERC20", GMONIC_REWARD);
    
    const stakeBalance = await stakeToken.balanceOf(GMONIC_STAKING);
    const rewardBalance = await rewardToken.balanceOf(GMONIC_STAKING);
    
    console.log("\n   Token Balances in Contract:");
    console.log("      Stake Token (gMONIC):", hre.ethers.formatEther(stakeBalance));
    console.log("      Reward Token (gMONIC):", hre.ethers.formatEther(rewardBalance));
    
    console.log("\n" + "=".repeat(60));
    console.log("📝 Available Admin Actions:");
    console.log("=".repeat(60));
    console.log("\n1. SWEEP TOKEN (adminSweep)");
    console.log("   - Menarik token ERC20 apapun dari contract");
    console.log("   - Set ACTION = 'sweep'");
    console.log("   - Set SWEEP_TOKEN = address token");
    console.log("   - Set SWEEP_AMOUNT = jumlah dalam wei");
    console.log("\n2. EMERGENCY WITHDRAW ALL (emergencyWithdrawAll)");
    console.log("   - ⚠️  DANGER: Menarik SEMUA staked token dari pool");
    console.log("   - User akan kehilangan stake mereka!");
    console.log("   - Set ACTION = 'emergencyWithdrawAll'");
    console.log("   - Set POOL_ID = pool yang ingin di-withdraw");
    return;
  }

  // ============ SWEEP ============
  if (ACTION === "sweep") {
    console.log("\n🧹 Executing adminSweep...");
    console.log("   Token:", SWEEP_TOKEN);
    console.log("   Amount:", hre.ethers.formatEther(SWEEP_AMOUNT));
    
    const tx = await staking.adminSweep(SWEEP_TOKEN, SWEEP_AMOUNT);
    console.log("   TX Hash:", tx.hash);
    await tx.wait();
    console.log("   ✅ Sweep completed!");
    return;
  }

  // ============ EMERGENCY WITHDRAW ALL ============
  if (ACTION === "emergencyWithdrawAll") {
    console.log("\n⚠️  DANGER: Executing emergencyWithdrawAll...");
    console.log("   Pool ID:", POOL_ID);
    
    // Check pool info first
    const poolInfo = await staking.poolInfo(POOL_ID);
    console.log("   Total Staked:", hre.ethers.formatEther(poolInfo.totalStaked), "gMONIC");
    
    if (poolInfo.totalStaked === 0n) {
      console.log("   ❌ No tokens in pool to withdraw!");
      return;
    }
    
    console.log("\n   ⚠️  WARNING: This will withdraw ALL staked tokens!");
    console.log("   ⚠️  Users will lose their stakes!");
    console.log("   ⚠️  Proceeding in 3 seconds...");
    
    await new Promise(r => setTimeout(r, 3000));
    
    const tx = await staking.emergencyWithdrawAll(POOL_ID);
    console.log("   TX Hash:", tx.hash);
    await tx.wait();
    console.log("   ✅ Emergency withdraw all completed!");
    
    // Verify
    const newPoolInfo = await staking.poolInfo(POOL_ID);
    console.log("   New Total Staked:", hre.ethers.formatEther(newPoolInfo.totalStaked), "gMONIC");
    return;
  }

  console.log("\n❌ Unknown action:", ACTION);
  console.log("   Valid actions: 'check', 'sweep', 'emergencyWithdrawAll'");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Error:", error);
    process.exit(1);
  });
