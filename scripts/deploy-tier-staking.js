const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("═".repeat(60));
  console.log("🚀 DEPLOYING TIER STAKING TO MONAD MAINNET");
  console.log("═".repeat(60));
  console.log("Deployer:", deployer.address);
  
  const balance = await deployer.provider.getBalance(deployer.address);
  console.log("Balance:", hre.ethers.formatEther(balance), "MON");
  console.log("");

  // QUICK Token on Monad
  const QUICK_TOKEN = "0x6d42eFC8B2EC16cC61B47BfC2ABb38D570Faabb5";

  console.log("📋 Configuration:");
  console.log("   QUICK Token:", QUICK_TOKEN);
  console.log("");

  // Deploy TierStaking
  console.log("📦 Deploying TierStaking...");
  const TierStaking = await hre.ethers.getContractFactory("TierStaking");
  const tierStaking = await TierStaking.deploy(QUICK_TOKEN);
  await tierStaking.waitForDeployment();
  const tierStakingAddress = await tierStaking.getAddress();
  console.log("✅ TierStaking deployed to:", tierStakingAddress);
  console.log("");

  // Verify tier configuration
  console.log("🔍 Verifying tier configuration...");
  for (let i = 0; i <= 5; i++) {
    const tier = await tierStaking.getTierInfo(i);
    console.log(`   Tier ${i}: ${hre.ethers.formatEther(tier.minStake)} QUICK, ${tier.weight}x weight, guaranteed: ${tier.guaranteed}`);
  }
  console.log("");

  // Summary
  console.log("═".repeat(60));
  console.log("🎉 DEPLOYMENT COMPLETE");
  console.log("═".repeat(60));
  console.log("");
  console.log("Contract Addresses:");
  console.log("   TierStaking:", tierStakingAddress);
  console.log("");
  console.log("Tier Requirements:");
  console.log("   Tier 0: 0 QUICK (No access)");
  console.log("   Tier 1: 100 QUICK (1x weight)");
  console.log("   Tier 2: 500 QUICK (2x weight)");
  console.log("   Tier 3: 2,000 QUICK (5x weight)");
  console.log("   Tier 4: 5,000 QUICK (10x weight)");
  console.log("   Tier 5: 10,000 QUICK (20x weight, guaranteed)");
  console.log("");
  console.log("Next Steps:");
  console.log("   1. Set TierStaking address in IDOFactory");
  console.log("   2. Users stake QUICK to get tier");
  console.log("   3. Create private IDO with tier requirement");
  console.log("");

  // Save deployment info
  const fs = require("fs");
  const deploymentInfo = {
    network: "monadMainnet",
    chainId: 143,
    deployer: deployer.address,
    timestamp: new Date().toISOString(),
    contracts: {
      TierStaking: tierStakingAddress,
    },
    config: {
      quickToken: QUICK_TOKEN,
      lockPeriod: "7 days",
      tiers: {
        0: { minStake: "0", weight: 0, guaranteed: false },
        1: { minStake: "100", weight: 1, guaranteed: false },
        2: { minStake: "500", weight: 2, guaranteed: false },
        3: { minStake: "2000", weight: 5, guaranteed: false },
        4: { minStake: "5000", weight: 10, guaranteed: false },
        5: { minStake: "10000", weight: 20, guaranteed: true },
      }
    }
  };

  fs.writeFileSync(
    "tier-staking-deployment.json",
    JSON.stringify(deploymentInfo, null, 2)
  );
  console.log("📄 Deployment info saved to tier-staking-deployment.json");

  // Verification command
  console.log("");
  console.log("📝 To verify on explorer:");
  console.log(`npx hardhat verify --network monadMainnet ${tierStakingAddress} "${QUICK_TOKEN}"`);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
