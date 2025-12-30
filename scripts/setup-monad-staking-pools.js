/**
 * Setup Pools untuk MonadStaking Contract
 * Jalankan dengan admin private key
 * 
 * Usage: npx hardhat run scripts/setup-monad-staking-pools.js --network monadMainnet
 */

const hre = require("hardhat");
const fs = require("fs");

async function main() {
  console.log("=".repeat(60));
  console.log("🏊 SETUP MONAD STAKING POOLS");
  console.log("=".repeat(60));

  // Contract yang sudah deployed
  const STAKING_ADDRESS = "0x5ef9Ab66E17b2faF115181375f0d36693d903b2C";
  const WMON_ADDRESS = "0x7A3aD02f5c56BAdFbaCd3774B64Ebe39781B0df9";
  
  const [signer] = await hre.ethers.getSigners();
  
  console.log(`\n📋 Configuration:`);
  console.log(`   MonadStaking: ${STAKING_ADDRESS}`);
  console.log(`   Signer: ${signer.address}`);

  // Connect to contract
  const MonadStaking = await hre.ethers.getContractFactory("MonadStaking");
  const staking = MonadStaking.attach(STAKING_ADDRESS);

  // Check owner
  const owner = await staking.owner();
  console.log(`   Contract Owner: ${owner}`);
  
  if (owner.toLowerCase() !== signer.address.toLowerCase()) {
    console.error("\n❌ You are not the owner!");
    console.log(`   Expected: ${owner}`);
    console.log(`   Got: ${signer.address}`);
    console.log("\n💡 Update PRIVATE_KEY di .env dengan admin private key");
    process.exit(1);
  }

  // Check existing pools
  const poolLength = await staking.poolLength();
  console.log(`   Existing Pools: ${poolLength}`);

  if (poolLength > 0n) {
    console.log("\n⚠️  Pools already exist!");
    const pool0 = await staking.poolInfo(0);
    console.log(`   Pool 0: isNative=${pool0.isNative}, totalStaked=${pool0.totalStaked}`);
  } else {
    // Add Pool 0: Native MON staking
    console.log("\n📦 Adding Pool 0: Stake MON → Earn wMON");
    const MON_REWARD_PER_SECOND = hre.ethers.parseEther("0.0001");
    
    const tx1 = await staking.addPool(
      "0x0000000000000000000000000000000000000000",
      MON_REWARD_PER_SECOND,
      true
    );
    console.log(`   Tx: ${tx1.hash}`);
    await tx1.wait();
    console.log("   ✅ Pool 0 added!");
  }

  // Transfer wMON rewards ke contract
  console.log("\n💰 Checking wMON balance...");
  const wMON = await hre.ethers.getContractAt("IERC20", WMON_ADDRESS);
  const wmonBalance = await wMON.balanceOf(signer.address);
  console.log(`   Your wMON: ${hre.ethers.formatEther(wmonBalance)}`);

  const contractWmonBalance = await wMON.balanceOf(STAKING_ADDRESS);
  console.log(`   Contract wMON: ${hre.ethers.formatEther(contractWmonBalance)}`);

  // Transfer 1000 wMON untuk rewards (adjust sesuai kebutuhan)
  const TRANSFER_AMOUNT = hre.ethers.parseEther("1000");
  
  if (wmonBalance >= TRANSFER_AMOUNT && contractWmonBalance < TRANSFER_AMOUNT) {
    console.log(`\n📤 Transferring ${hre.ethers.formatEther(TRANSFER_AMOUNT)} wMON to contract...`);
    const tx2 = await wMON.transfer(STAKING_ADDRESS, TRANSFER_AMOUNT);
    console.log(`   Tx: ${tx2.hash}`);
    await tx2.wait();
    console.log("   ✅ wMON transferred!");
  } else if (wmonBalance < TRANSFER_AMOUNT) {
    console.log(`\n⚠️  Insufficient wMON balance to transfer`);
    console.log(`   Need: ${hre.ethers.formatEther(TRANSFER_AMOUNT)}`);
    console.log(`   Have: ${hre.ethers.formatEther(wmonBalance)}`);
  } else {
    console.log("\n✅ Contract already has sufficient wMON");
  }

  // Save deployment info
  const deploymentInfo = {
    network: hre.network.name,
    chainId: (await hre.ethers.provider.getNetwork()).chainId.toString(),
    contracts: {
      MonadStaking: STAKING_ADDRESS,
      wMON: WMON_ADDRESS
    },
    pools: [
      {
        poolId: 0,
        name: "Stake MON → Earn wMON",
        stakingToken: "Native MON",
        rewardToken: "wMON",
        lockDuration: "7 days"
      }
    ],
    updatedAt: new Date().toISOString()
  };

  fs.writeFileSync(
    "monad-staking-deployment.json",
    JSON.stringify(deploymentInfo, null, 2)
  );

  console.log("\n" + "=".repeat(60));
  console.log("✅ SETUP COMPLETE!");
  console.log("=".repeat(60));
  console.log(`\n📍 MonadStaking: ${STAKING_ADDRESS}`);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Error:", error);
    process.exit(1);
  });
