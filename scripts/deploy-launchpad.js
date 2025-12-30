const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("Deploying MemeLaunchpad with account:", deployer.address);
  console.log("Account balance:", (await deployer.provider.getBalance(deployer.address)).toString());

  // Deploy MemeLaunchpad
  console.log("\n📦 Deploying MemeLaunchpad...");
  const MemeLaunchpad = await hre.ethers.getContractFactory("MemeLaunchpad");
  const launchpad = await MemeLaunchpad.deploy();
  await launchpad.waitForDeployment();
  const launchpadAddress = await launchpad.getAddress();
  console.log("✅ MemeLaunchpad deployed to:", launchpadAddress);

  // Set platform fee to 2.5%
  console.log("\n⚙️ Setting platform fee to 2.5%...");
  const setFeeTx = await launchpad.setPlatformFee(250);
  await setFeeTx.wait();
  console.log("✅ Platform fee set");

  // Verify current fee
  const currentFee = await launchpad.platformFee();
  console.log("📊 Current platform fee:", currentFee.toString(), "basis points (", Number(currentFee) / 100, "%)");

  // Summary
  console.log("\n" + "=".repeat(60));
  console.log("🚀 LAUNCHPAD DEPLOYMENT COMPLETE");
  console.log("=".repeat(60));
  console.log("MemeLaunchpad:", launchpadAddress);
  console.log("Platform Fee: 2.5%");
  console.log("=".repeat(60));

  // Save deployment info
  const fs = require("fs");
  const deploymentInfo = {
    network: hre.network.name,
    deployer: deployer.address,
    timestamp: new Date().toISOString(),
    contracts: {
      MemeLaunchpad: launchpadAddress,
    },
    config: {
      platformFee: "2.5%",
    }
  };

  fs.writeFileSync(
    "launchpad-deployment.json",
    JSON.stringify(deploymentInfo, null, 2)
  );
  console.log("\n📄 Deployment info saved to launchpad-deployment.json");

  // Verification command
  console.log("\n📝 To verify on explorer:");
  console.log(`npx hardhat verify --network ${hre.network.name} ${launchpadAddress}`);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
