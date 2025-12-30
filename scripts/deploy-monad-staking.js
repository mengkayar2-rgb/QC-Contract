/**
 * Deploy Script: MonadStaking Contract
 * 
 * Deploy ke Monad Mainnet dengan konfigurasi:
 * - Admin: 0xD0182EB7139dB53194A143a0D64F4B445bfd83bA
 * - wMON (Reward Token): 0x7A3aD02f5c56BAdFbaCd3774B64Ebe39781B0df9
 * 
 * Usage: npx hardhat run scripts/deploy-monad-staking.js --network monadMainnet
 */

const hre = require("hardhat");
const fs = require("fs");

async function main() {
  console.log("=".repeat(60));
  console.log("🚀 DEPLOYING MONAD STAKING CONTRACT");
  console.log("=".repeat(60));

  // Configuration
  const ADMIN_ADDRESS = "0xD0182EB7139dB53194A143a0D64F4B445bfd83bA";
  const WMON_ADDRESS = "0x7A3aD02f5c56BAdFbaCd3774B64Ebe39781B0df9";
  
  // Optional: MONIC token address untuk pool ERC20 (ganti dengan address yang benar)
  const MONIC_ADDRESS = "0x0000000000000000000000000000000000000000"; // TODO: Update dengan address MONIC

  const [deployer] = await hre.ethers.getSigners();
  
  console.log("\n📋 Deployment Configuration:");
  console.log(`   Deployer: ${deployer.address}`);
  console.log(`   Admin: ${ADMIN_ADDRESS}`);
  console.log(`   wMON (Reward): ${WMON_ADDRESS}`);
  console.log(`   Network: ${hre.network.name}`);

  // Check balance
  const balance = await hre.ethers.provider.getBalance(deployer.address);
  console.log(`   Balance: ${hre.ethers.formatEther(balance)} MON`);

  if (balance < hre.ethers.parseEther("0.1")) {
    console.log("\n⚠️  Warning: Low balance, deployment might fail");
  }

  // Deploy MonadStaking
  console.log("\n📦 Deploying MonadStaking...");
  
  const MonadStaking = await hre.ethers.getContractFactory("MonadStaking");
  const monadStaking = await MonadStaking.deploy(
    WMON_ADDRESS,  // reward token (wMON)
    ADMIN_ADDRESS  // admin/owner
  );

  await monadStaking.waitForDeployment();
  const stakingAddress = await monadStaking.getAddress();
  
  console.log(`✅ MonadStaking deployed: ${stakingAddress}`);

  // Setup initial pools
  console.log("\n🏊 Setting up initial pools...");

  // Pool 0: Native MON staking (earn wMON)
  // Reward: 0.0001 wMON per second (~8.64 wMON per day per pool)
  const MON_REWARD_PER_SECOND = hre.ethers.parseEther("0.0001");
  
  console.log("   Adding Pool 0: Stake MON → Earn wMON");
  const tx1 = await monadStaking.addPool(
    "0x0000000000000000000000000000000000000000", // address(0) untuk native
    MON_REWARD_PER_SECOND,
    true // isNative = true
  );
  await tx1.wait();
  console.log("   ✅ Pool 0 added (Native MON)");

  // Pool 1: MONIC staking (earn wMON) - hanya jika MONIC address valid
  if (MONIC_ADDRESS !== "0x0000000000000000000000000000000000000000") {
    const MONIC_REWARD_PER_SECOND = hre.ethers.parseEther("0.00005");
    
    console.log("   Adding Pool 1: Stake MONIC → Earn wMON");
    const tx2 = await monadStaking.addPool(
      MONIC_ADDRESS,
      MONIC_REWARD_PER_SECOND,
      false // isNative = false
    );
    await tx2.wait();
    console.log("   ✅ Pool 1 added (MONIC)");
  } else {
    console.log("   ⏭️  Skipping MONIC pool (address not set)");
  }

  // Save deployment info
  const deploymentInfo = {
    network: hre.network.name,
    chainId: (await hre.ethers.provider.getNetwork()).chainId.toString(),
    deployer: deployer.address,
    admin: ADMIN_ADDRESS,
    contracts: {
      MonadStaking: stakingAddress,
      wMON: WMON_ADDRESS,
      MONIC: MONIC_ADDRESS
    },
    pools: [
      {
        poolId: 0,
        name: "Stake MON → Earn wMON",
        stakingToken: "Native MON",
        rewardToken: "wMON",
        rewardPerSecond: MON_REWARD_PER_SECOND.toString(),
        lockDuration: "7 days"
      }
    ],
    deployedAt: new Date().toISOString(),
    txHash: monadStaking.deploymentTransaction()?.hash
  };

  fs.writeFileSync(
    "monad-staking-deployment.json",
    JSON.stringify(deploymentInfo, null, 2)
  );

  // Summary
  console.log("\n" + "=".repeat(60));
  console.log("✅ DEPLOYMENT COMPLETE!");
  console.log("=".repeat(60));
  console.log(`\n📍 Contract Addresses:`);
  console.log(`   MonadStaking: ${stakingAddress}`);
  console.log(`   wMON (Reward): ${WMON_ADDRESS}`);
  console.log(`\n📊 Pools Created:`);
  console.log(`   Pool 0: Stake MON → Earn wMON (7 day lock)`);
  console.log(`\n📁 Deployment saved to: monad-staking-deployment.json`);
  
  console.log("\n⚠️  IMPORTANT NEXT STEPS:");
  console.log("   1. Transfer wMON tokens ke contract untuk rewards");
  console.log("   2. Verify contract di block explorer");
  console.log("   3. Update frontend dengan contract address baru");
  
  if (MONIC_ADDRESS === "0x0000000000000000000000000000000000000000") {
    console.log("\n💡 Untuk menambah MONIC pool nanti:");
    console.log(`   npx hardhat run scripts/add-monic-pool.js --network monadMainnet`);
  }

  return stakingAddress;
}

main()
  .then((address) => {
    console.log(`\n🎉 Success! Contract: ${address}`);
    process.exit(0);
  })
  .catch((error) => {
    console.error("\n❌ Deployment failed:", error);
    process.exit(1);
  });
