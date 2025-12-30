/**
 * Add MONIC Pool ke MonadStaking Contract
 * 
 * Usage: npx hardhat run scripts/add-monic-pool.js --network monadMainnet
 */

const hre = require("hardhat");
const fs = require("fs");

async function main() {
  console.log("=".repeat(60));
  console.log("🏊 ADDING MONIC POOL TO MONAD STAKING");
  console.log("=".repeat(60));

  // Load deployment info
  let deployment;
  try {
    deployment = JSON.parse(fs.readFileSync("monad-staking-deployment.json", "utf8"));
  } catch (e) {
    console.error("❌ monad-staking-deployment.json not found!");
    console.log("   Run deploy-monad-staking.js first");
    process.exit(1);
  }

  const STAKING_ADDRESS = deployment.contracts.MonadStaking;
  
  // TODO: Update dengan address MONIC yang benar
  const MONIC_ADDRESS = "0x0000000000000000000000000000000000000000";
  
  if (MONIC_ADDRESS === "0x0000000000000000000000000000000000000000") {
    console.error("❌ Please update MONIC_ADDRESS in this script!");
    process.exit(1);
  }

  const [deployer] = await hre.ethers.getSigners();
  
  console.log(`\n📋 Configuration:`);
  console.log(`   MonadStaking: ${STAKING_ADDRESS}`);
  console.log(`   MONIC Token: ${MONIC_ADDRESS}`);
  console.log(`   Caller: ${deployer.address}`);

  // Connect to contract
  const MonadStaking = await hre.ethers.getContractFactory("MonadStaking");
  const staking = MonadStaking.attach(STAKING_ADDRESS);

  // Check owner
  const owner = await staking.owner();
  console.log(`   Contract Owner: ${owner}`);
  
  if (owner.toLowerCase() !== deployer.address.toLowerCase()) {
    console.error("❌ You are not the owner of this contract!");
    process.exit(1);
  }

  // Add MONIC pool
  // Reward: 0.00005 wMON per second
  const MONIC_REWARD_PER_SECOND = hre.ethers.parseEther("0.00005");
  
  console.log("\n📦 Adding MONIC pool...");
  const tx = await staking.addPool(
    MONIC_ADDRESS,
    MONIC_REWARD_PER_SECOND,
    false // isNative = false
  );
  
  console.log(`   Tx: ${tx.hash}`);
  await tx.wait();

  // Get pool info
  const poolLength = await staking.poolLength();
  console.log(`\n✅ MONIC Pool added!`);
  console.log(`   Pool ID: ${poolLength - 1n}`);
  console.log(`   Reward: ${hre.ethers.formatEther(MONIC_REWARD_PER_SECOND)} wMON/second`);

  // Update deployment file
  deployment.contracts.MONIC = MONIC_ADDRESS;
  deployment.pools.push({
    poolId: Number(poolLength - 1n),
    name: "Stake MONIC → Earn wMON",
    stakingToken: MONIC_ADDRESS,
    rewardToken: "wMON",
    rewardPerSecond: MONIC_REWARD_PER_SECOND.toString(),
    lockDuration: "7 days"
  });
  deployment.updatedAt = new Date().toISOString();

  fs.writeFileSync(
    "monad-staking-deployment.json",
    JSON.stringify(deployment, null, 2)
  );

  console.log("\n📁 Deployment file updated");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Error:", error);
    process.exit(1);
  });
