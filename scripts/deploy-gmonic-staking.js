const hre = require("hardhat");

/**
 * Deploy GmonicStaking Contract
 * 
 * Stake: gMONIC (0xE60F34d23A15B3bB21a60Db26955002F18ef7777)
 * Reward: gMONIC (0x8002f04f9BDAE352eA3155B8Da985319c225dc75)
 */

const GMONIC_STAKE = "0xE60F34d23A15B3bB21a60Db26955002F18ef7777";
const GMONIC_REWARD = "0x8002f04f9BDAE352eA3155B8Da985319c225dc75";
const ADMIN = "0xD0182EB7139dB53194A143a0D64F4B445bfd83bA";

// Reward rate: 0.01 gMONIC per second (~864 gMONIC/day)
const REWARD_PER_SECOND = hre.ethers.parseEther("0.01");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  
  console.log("=".repeat(60));
  console.log("🚀 Deploying GmonicStaking Contract");
  console.log("=".repeat(60));
  console.log("\n📋 Configuration:");
  console.log("   Deployer:", deployer.address);
  console.log("   Admin:", ADMIN);
  console.log("   Stake Token (gMONIC):", GMONIC_STAKE);
  console.log("   Reward Token (gMONIC):", GMONIC_REWARD);
  console.log("   Reward/Second:", hre.ethers.formatEther(REWARD_PER_SECOND), "gMONIC");
  
  // Deploy contract
  console.log("\n⏳ Deploying GmonicStaking...");
  const GmonicStaking = await hre.ethers.getContractFactory("GmonicStaking");
  const staking = await GmonicStaking.deploy(GMONIC_REWARD, ADMIN);
  await staking.waitForDeployment();
  
  const stakingAddress = await staking.getAddress();
  console.log("   ✅ GmonicStaking deployed:", stakingAddress);
  
  // Add pool: Stake gMONIC earn gMONIC
  console.log("\n⏳ Adding Pool 0: Stake gMONIC → Earn gMONIC...");
  const addPoolTx = await staking.addPool(GMONIC_STAKE, REWARD_PER_SECOND);
  await addPoolTx.wait();
  console.log("   ✅ Pool 0 added!");
  
  // Verify pool info
  const poolInfo = await staking.poolInfo(0);
  console.log("\n📊 Pool 0 Info:");
  console.log("   Staking Token:", poolInfo.stakingToken);
  console.log("   Reward/Second:", hre.ethers.formatEther(poolInfo.rewardPerSecond), "gMONIC");
  console.log("   Is Active:", poolInfo.isActive);
  
  // Save deployment info
  const fs = require("fs");
  const deploymentInfo = {
    network: hre.network.name,
    timestamp: new Date().toISOString(),
    contracts: {
      GmonicStaking: stakingAddress,
    },
    tokens: {
      stakeToken: GMONIC_STAKE,
      rewardToken: GMONIC_REWARD,
    },
    admin: ADMIN,
    pools: [
      {
        poolId: 0,
        name: "Stake gMONIC → Earn gMONIC",
        stakingToken: GMONIC_STAKE,
        rewardPerSecond: hre.ethers.formatEther(REWARD_PER_SECOND),
      }
    ]
  };
  
  fs.writeFileSync(
    "gmonic-staking-deployment.json",
    JSON.stringify(deploymentInfo, null, 2)
  );
  console.log("\n💾 Deployment info saved to gmonic-staking-deployment.json");
  
  console.log("\n" + "=".repeat(60));
  console.log("✅ DEPLOYMENT COMPLETE!");
  console.log("=".repeat(60));
  console.log("\n📝 Next Steps:");
  console.log("   1. Transfer gMONIC reward tokens to contract:", stakingAddress);
  console.log("   2. Update frontend with new contract address");
  console.log("   3. Deploy frontend");
  console.log("\n⚠️  Admin Functions Available:");
  console.log("   - adminSweep(token, amount): Sweep any ERC20 token");
  console.log("   - emergencyWithdrawAll(poolId): Withdraw ALL staked tokens (DANGER!)");
  console.log("   - updatePool(poolId, rewardPerSecond, isActive): Update pool params");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Error:", error);
    process.exit(1);
  });
