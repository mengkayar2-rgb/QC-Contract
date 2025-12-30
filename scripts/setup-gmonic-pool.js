const hre = require("hardhat");

/**
 * Setup Pool untuk GmonicStaking
 * Jalankan dengan wallet admin: 0xD0182EB7139dB53194A143a0D64F4B445bfd83bA
 */

const GMONIC_STAKING = "0xdf649587323d2AF6C90eB44EB31Da12D87Fe7C91";
const GMONIC_STAKE = "0xE60F34d23A15B3bB21a60Db26955002F18ef7777";

// Reward rate: 0.01 gMONIC per second (~864 gMONIC/day)
const REWARD_PER_SECOND = hre.ethers.parseEther("0.01");

async function main() {
  const [signer] = await hre.ethers.getSigners();
  
  console.log("=".repeat(60));
  console.log("🔧 Setup GmonicStaking Pool");
  console.log("=".repeat(60));
  console.log("\n📋 Info:");
  console.log("   Signer:", signer.address);
  console.log("   Contract:", GMONIC_STAKING);
  
  const staking = await hre.ethers.getContractAt("GmonicStaking", GMONIC_STAKING);
  
  // Check owner
  const owner = await staking.owner();
  console.log("   Owner:", owner);
  
  if (owner.toLowerCase() !== signer.address.toLowerCase()) {
    console.log("\n❌ ERROR: You are not the owner!");
    console.log("   Required:", owner);
    console.log("   Current:", signer.address);
    return;
  }
  
  // Check pool length
  const poolLength = await staking.poolLength();
  console.log("   Current Pools:", poolLength.toString());
  
  if (poolLength > 0n) {
    console.log("\n⚠️  Pool already exists!");
    const poolInfo = await staking.poolInfo(0);
    console.log("   Pool 0 Staking Token:", poolInfo.stakingToken);
    console.log("   Pool 0 Reward/Second:", hre.ethers.formatEther(poolInfo.rewardPerSecond));
    console.log("   Pool 0 Total Staked:", hre.ethers.formatEther(poolInfo.totalStaked));
    console.log("   Pool 0 Is Active:", poolInfo.isActive);
    return;
  }
  
  // Add pool
  console.log("\n⏳ Adding Pool 0: Stake gMONIC → Earn gMONIC...");
  const tx = await staking.addPool(GMONIC_STAKE, REWARD_PER_SECOND);
  console.log("   TX Hash:", tx.hash);
  await tx.wait();
  console.log("   ✅ Pool 0 added!");
  
  // Verify
  const newPoolInfo = await staking.poolInfo(0);
  console.log("\n📊 Pool 0 Info:");
  console.log("   Staking Token:", newPoolInfo.stakingToken);
  console.log("   Reward/Second:", hre.ethers.formatEther(newPoolInfo.rewardPerSecond), "gMONIC");
  console.log("   Is Active:", newPoolInfo.isActive);
  
  console.log("\n" + "=".repeat(60));
  console.log("✅ SETUP COMPLETE!");
  console.log("=".repeat(60));
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Error:", error);
    process.exit(1);
  });
