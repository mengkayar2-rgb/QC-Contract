const hre = require("hardhat");

const GMONIC_STAKING = "0xdf649587323d2AF6C90eB44EB31Da12D87Fe7C91";
const GMONIC_STAKE = "0xE60F34d23A15B3bB21a60Db26955002F18ef7777";
const GMONIC_REWARD = "0x8002f04f9BDAE352eA3155B8Da985319c225dc75";

async function main() {
  console.log("=".repeat(60));
  console.log("🔍 Checking GmonicStaking Contract");
  console.log("=".repeat(60));
  
  const staking = await hre.ethers.getContractAt("GmonicStaking", GMONIC_STAKING);
  
  // Basic info
  const owner = await staking.owner();
  const poolLength = await staking.poolLength();
  
  console.log("\n📋 Contract Info:");
  console.log("   Address:", GMONIC_STAKING);
  console.log("   Owner:", owner);
  console.log("   Pool Count:", poolLength.toString());
  
  // Check reward token balance
  const rewardToken = await hre.ethers.getContractAt("IERC20", GMONIC_REWARD);
  const rewardBalance = await rewardToken.balanceOf(GMONIC_STAKING);
  console.log("   Reward Balance:", hre.ethers.formatEther(rewardBalance), "gMONIC");
  
  if (poolLength > 0n) {
    console.log("\n📊 Pool 0 Info:");
    const poolInfo = await staking.poolInfo(0);
    console.log("   Staking Token:", poolInfo.stakingToken);
    console.log("   Total Staked:", hre.ethers.formatEther(poolInfo.totalStaked), "gMONIC");
    console.log("   Reward/Second:", hre.ethers.formatEther(poolInfo.rewardPerSecond), "gMONIC");
    console.log("   Is Active:", poolInfo.isActive);
    
    // Check if staking token matches
    if (poolInfo.stakingToken.toLowerCase() === GMONIC_STAKE.toLowerCase()) {
      console.log("   ✅ Staking token matches!");
    } else {
      console.log("   ❌ Staking token MISMATCH!");
      console.log("      Expected:", GMONIC_STAKE);
      console.log("      Got:", poolInfo.stakingToken);
    }
  } else {
    console.log("\n❌ NO POOLS FOUND! Need to run setup-gmonic-pool.js");
  }
  
  console.log("\n" + "=".repeat(60));
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Error:", error);
    process.exit(1);
  });
