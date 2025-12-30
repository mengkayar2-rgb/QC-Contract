const hre = require("hardhat");

/**
 * Deploy MultiPoolStaking Contract
 * 
 * Tokens:
 * - Stake: gMONIC (0xE60F34d23A15B3bB21a60Db26955002F18ef7777)
 * - Reward: gMONIC (0x8002f04f9BDAE352eA3155B8Da985319c225dc75)
 * - Admin: 0xD0182EB7139dB53194A143a0D64F4B445bfd83bA
 */

const REWARD_TOKEN = "0x8002f04f9BDAE352eA3155B8Da985319c225dc75"; // gMONIC (earn)
const STAKING_TOKEN = "0xE60F34d23A15B3bB21a60Db26955002F18ef7777"; // gMONIC (stake)
const ADMIN_ADDRESS = "0xD0182EB7139dB53194A143a0D64F4B445bfd83bA";

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  
  console.log("=".repeat(60));
  console.log("🚀 DEPLOYING MULTIPOOL STAKING CONTRACT");
  console.log("=".repeat(60));
  console.log("\n📋 Configuration:");
  console.log("   Deployer:", deployer.address);
  console.log("   Reward Token:", REWARD_TOKEN);
  console.log("   Staking Token:", STAKING_TOKEN);
  console.log("   Admin:", ADMIN_ADDRESS);
  
  const balance = await hre.ethers.provider.getBalance(deployer.address);
  console.log("   Balance:", hre.ethers.formatEther(balance), "MON");
  
  // Get current block
  const currentBlock = await hre.ethers.provider.getBlockNumber();
  const startBlock = currentBlock + 100; // Start dalam 100 blok
  
  // Reward per block: 0.01 gMONIC per block
  // ~2 detik per block = 43200 blocks/day = 432 gMONIC/day
  const rewardPerBlock = hre.ethers.parseEther("0.01");
  
  console.log("\n📊 Staking Parameters:");
  console.log("   Current Block:", currentBlock);
  console.log("   Start Block:", startBlock);
  console.log("   Reward Per Block:", hre.ethers.formatEther(rewardPerBlock), "gMONIC");
  console.log("   Lock Period: 7 days (604800 seconds)");
  
  // Deploy contract
  console.log("\n⏳ Deploying MultiPoolStaking...");
  
  const MultiPoolStaking = await hre.ethers.getContractFactory("MultiPoolStaking");
  const staking = await MultiPoolStaking.deploy(
    REWARD_TOKEN,
    rewardPerBlock,
    startBlock
  );
  
  await staking.waitForDeployment();
  const stakingAddress = await staking.getAddress();
  
  console.log("✅ MultiPoolStaking deployed to:", stakingAddress);
  
  // Add staking pool
  console.log("\n⏳ Adding staking pool (gMONIC → gMONIC)...");
  
  const allocPoint = 1000; // Pool weight
  const tx = await staking.addPool(allocPoint, STAKING_TOKEN, true);
  await tx.wait();
  
  console.log("✅ Pool added!");
  console.log("   Pool ID: 0");
  console.log("   Staking Token:", STAKING_TOKEN);
  console.log("   Allocation Point:", allocPoint);
  
  // Transfer ownership to admin
  if (deployer.address.toLowerCase() !== ADMIN_ADDRESS.toLowerCase()) {
    console.log("\n⏳ Transferring ownership to admin...");
    const ownerTx = await staking.transferOwnership(ADMIN_ADDRESS);
    await ownerTx.wait();
    console.log("✅ Ownership transferred to:", ADMIN_ADDRESS);
  }
  
  // Save deployment info
  const deploymentInfo = {
    network: hre.network.name,
    chainId: (await hre.ethers.provider.getNetwork()).chainId.toString(),
    contracts: {
      MultiPoolStaking: stakingAddress,
      RewardToken: REWARD_TOKEN,
      StakingToken: STAKING_TOKEN
    },
    admin: ADMIN_ADDRESS,
    pools: [
      {
        poolId: 0,
        name: "Stake gMONIC → Earn gMONIC",
        stakingToken: STAKING_TOKEN,
        rewardToken: REWARD_TOKEN,
        allocPoint: allocPoint,
        rewardPerBlock: rewardPerBlock.toString(),
        lockDuration: "7 days (604800 seconds)"
      }
    ],
    parameters: {
      startBlock: startBlock,
      rewardPerBlock: rewardPerBlock.toString(),
      rewardPerBlockFormatted: hre.ethers.formatEther(rewardPerBlock) + " gMONIC"
    },
    deployedAt: new Date().toISOString(),
    deployer: deployer.address
  };
  
  const fs = require("fs");
  fs.writeFileSync(
    "multipool-staking-deployment.json",
    JSON.stringify(deploymentInfo, null, 2)
  );
  
  console.log("\n" + "=".repeat(60));
  console.log("📄 DEPLOYMENT SUMMARY");
  console.log("=".repeat(60));
  console.log("\n✅ Contract Address:", stakingAddress);
  console.log("✅ Pool ID 0: Stake gMONIC → Earn gMONIC");
  console.log("✅ Lock Period: 7 days");
  console.log("✅ Reward Rate:", hre.ethers.formatEther(rewardPerBlock), "gMONIC/block");
  
  console.log("\n⚠️  IMPORTANT NEXT STEPS:");
  console.log("1. Transfer reward tokens (gMONIC) ke contract:", stakingAddress);
  console.log("2. Verify contract di explorer");
  console.log("3. Update frontend config dengan address baru");
  
  console.log("\n📝 Verification command:");
  console.log(`npx hardhat verify --network ${hre.network.name} ${stakingAddress} "${REWARD_TOKEN}" "${rewardPerBlock}" "${startBlock}"`);
  
  console.log("\n💾 Deployment info saved to: multipool-staking-deployment.json");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Deployment failed:", error);
    process.exit(1);
  });
