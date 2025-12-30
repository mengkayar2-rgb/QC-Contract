/**
 * Check MonadStaking Contract Status
 */

const hre = require("hardhat");

async function main() {
  const STAKING_ADDRESS = "0x5ef9Ab66E17b2faF115181375f0d36693d903b2C";
  const WMON_ADDRESS = "0x7A3aD02f5c56BAdFbaCd3774B64Ebe39781B0df9";

  console.log("=".repeat(60));
  console.log("📊 MONAD STAKING CONTRACT STATUS");
  console.log("=".repeat(60));

  const MonadStaking = await hre.ethers.getContractFactory("MonadStaking");
  const staking = MonadStaking.attach(STAKING_ADDRESS);

  const owner = await staking.owner();
  const poolLength = await staking.poolLength();
  const rewardToken = await staking.rewardToken();

  console.log(`\n📋 Contract Info:`);
  console.log(`   Address: ${STAKING_ADDRESS}`);
  console.log(`   Owner: ${owner}`);
  console.log(`   Reward Token: ${rewardToken}`);
  console.log(`   Pool Count: ${poolLength}`);

  // Check wMON balance
  const wMON = await hre.ethers.getContractAt("IERC20", WMON_ADDRESS);
  const contractBalance = await wMON.balanceOf(STAKING_ADDRESS);
  console.log(`   wMON Balance: ${hre.ethers.formatEther(contractBalance)}`);

  if (poolLength > 0n) {
    console.log(`\n🏊 Pools:`);
    for (let i = 0; i < poolLength; i++) {
      const pool = await staking.poolInfo(i);
      console.log(`   Pool ${i}:`);
      console.log(`     - Staking Token: ${pool.stakingToken}`);
      console.log(`     - Is Native: ${pool.isNative}`);
      console.log(`     - Total Staked: ${hre.ethers.formatEther(pool.totalStaked)}`);
      console.log(`     - Reward/sec: ${hre.ethers.formatEther(pool.rewardPerSecond)}`);
      console.log(`     - Active: ${pool.isActive}`);
    }
  }
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("Error:", error);
    process.exit(1);
  });
