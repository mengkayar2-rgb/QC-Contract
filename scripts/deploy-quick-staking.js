// Deploy StakeQuickEarnQuick contract
const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("Deploying StakeQuickEarnQuick with account:", deployer.address);

  const balance = await hre.ethers.provider.getBalance(deployer.address);
  console.log("Account balance:", hre.ethers.formatEther(balance), "MON");

  // QUICK Token address on Monad
  const QUICK_TOKEN = "0x6d42eFC8B2EC16cC61B47BfC2ABb38D570Faabb5";
  
  // Reward rate: 0.1 QUICK per block (in wei)
  const REWARD_RATE = hre.ethers.parseEther("0.1");

  console.log("\n=== Deployment Parameters ===");
  console.log("QUICK Token:", QUICK_TOKEN);
  console.log("Reward Rate:", hre.ethers.formatEther(REWARD_RATE), "QUICK per block");

  // Deploy contract
  console.log("\n🚀 Deploying StakeQuickEarnQuick...");
  
  const StakeQuickEarnQuick = await hre.ethers.getContractFactory("StakeQuickEarnQuick");
  const staking = await StakeQuickEarnQuick.deploy(
    QUICK_TOKEN,
    REWARD_RATE,
    { gasLimit: 3000000 }
  );

  await staking.waitForDeployment();
  const stakingAddress = await staking.getAddress();

  console.log("✅ StakeQuickEarnQuick deployed to:", stakingAddress);

  // Verify deployment
  console.log("\n=== Verifying Deployment ===");
  
  const quickToken = await staking.quickToken();
  const rewardRate = await staking.rewardRate();
  const minStake = await staking.minStake();
  const maxStake = await staking.maxStake();
  const lockPeriod = await staking.lockPeriod();
  const earlyWithdrawPenalty = await staking.earlyWithdrawPenalty();
  const compoundBonus = await staking.compoundBonus();
  const owner = await staking.owner();

  console.log("QUICK Token:", quickToken);
  console.log("Reward Rate:", hre.ethers.formatEther(rewardRate), "QUICK/block");
  console.log("Min Stake:", hre.ethers.formatEther(minStake), "QUICK");
  console.log("Max Stake:", hre.ethers.formatEther(maxStake), "QUICK");
  console.log("Lock Period:", Number(lockPeriod) / 86400, "days");
  console.log("Early Withdraw Penalty:", Number(earlyWithdrawPenalty), "%");
  console.log("Compound Bonus:", Number(compoundBonus), "%");
  console.log("Owner:", owner);

  // Save deployment info
  const deploymentInfo = {
    network: "Monad Mainnet",
    chainId: 143,
    contract: "StakeQuickEarnQuick",
    address: stakingAddress,
    quickToken: QUICK_TOKEN,
    rewardRate: REWARD_RATE.toString(),
    deployer: deployer.address,
    timestamp: new Date().toISOString(),
    parameters: {
      minStake: minStake.toString(),
      maxStake: maxStake.toString(),
      lockPeriod: lockPeriod.toString(),
      earlyWithdrawPenalty: earlyWithdrawPenalty.toString(),
      compoundBonus: compoundBonus.toString(),
    }
  };

  const fs = require("fs");
  fs.writeFileSync(
    "quick-staking-deployment.json",
    JSON.stringify(deploymentInfo, null, 2)
  );
  console.log("\n📄 Deployment info saved to quick-staking-deployment.json");

  console.log("\n=== NEXT STEPS ===");
  console.log("1. Fund the contract with QUICK tokens for rewards:");
  console.log(`   - Call fundRewards(amount) on ${stakingAddress}`);
  console.log("2. Update frontend with contract address");
  console.log("3. Test staking flow");

  return stakingAddress;
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
