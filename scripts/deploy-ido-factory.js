const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("═".repeat(60));
  console.log("🚀 DEPLOYING IDO FACTORY TO MONAD MAINNET");
  console.log("═".repeat(60));
  console.log("Deployer:", deployer.address);
  
  const balance = await deployer.provider.getBalance(deployer.address);
  console.log("Balance:", hre.ethers.formatEther(balance), "MON");
  console.log("");

  // Configuration
  const CREATION_FEE = hre.ethers.parseEther("1");     // 1 MON to create IDO
  const PLATFORM_FEE = 250;                             // 2.5% platform fee
  const FEE_RECIPIENT = deployer.address;               // Fee goes to deployer

  console.log("📋 Configuration:");
  console.log("   Creation Fee:", hre.ethers.formatEther(CREATION_FEE), "MON");
  console.log("   Platform Fee:", PLATFORM_FEE / 100, "%");
  console.log("   Fee Recipient:", FEE_RECIPIENT);
  console.log("");

  // Deploy IDOFactory
  console.log("📦 Deploying IDOFactory...");
  const IDOFactory = await hre.ethers.getContractFactory("IDOFactory");
  const factory = await IDOFactory.deploy(
    CREATION_FEE,
    PLATFORM_FEE,
    FEE_RECIPIENT
  );
  await factory.waitForDeployment();
  const factoryAddress = await factory.getAddress();
  console.log("✅ IDOFactory deployed to:", factoryAddress);
  console.log("");

  // Verify deployment
  console.log("🔍 Verifying deployment...");
  const creationFee = await factory.creationFeeMON();
  const platformFee = await factory.platformFee();
  const feeRecipient = await factory.feeRecipient();
  
  console.log("   Creation Fee:", hre.ethers.formatEther(creationFee), "MON");
  console.log("   Platform Fee:", Number(platformFee) / 100, "%");
  console.log("   Fee Recipient:", feeRecipient);
  console.log("");

  // Summary
  console.log("═".repeat(60));
  console.log("🎉 DEPLOYMENT COMPLETE");
  console.log("═".repeat(60));
  console.log("");
  console.log("Contract Addresses:");
  console.log("   IDOFactory:", factoryAddress);
  console.log("");
  console.log("Next Steps:");
  console.log("   1. Update frontend with factory address");
  console.log("   2. Create first IDO via createIDO()");
  console.log("   3. Deposit sale tokens to IDO pool");
  console.log("   4. Call activate() on IDO pool");
  console.log("");

  // Save deployment info
  const fs = require("fs");
  const deploymentInfo = {
    network: "monadMainnet",
    chainId: 143,
    deployer: deployer.address,
    timestamp: new Date().toISOString(),
    contracts: {
      IDOFactory: factoryAddress,
    },
    config: {
      creationFeeMON: hre.ethers.formatEther(CREATION_FEE),
      platformFee: PLATFORM_FEE / 100 + "%",
      feeRecipient: FEE_RECIPIENT,
    }
  };

  fs.writeFileSync(
    "ido-factory-deployment.json",
    JSON.stringify(deploymentInfo, null, 2)
  );
  console.log("📄 Deployment info saved to ido-factory-deployment.json");

  // Verification command
  console.log("");
  console.log("📝 To verify on explorer:");
  console.log(`npx hardhat verify --network monadMainnet ${factoryAddress} "${CREATION_FEE}" "${PLATFORM_FEE}" "${FEE_RECIPIENT}"`);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
