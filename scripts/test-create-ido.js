const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("Testing IDO creation with:", deployer.address);

  const IDO_FACTORY = "0xAC5b803B9384053F89d7528ec500a154384A85Ed";
  const QUICK_TOKEN = "0x6d42eFC8B2EC16cC61B47BfC2ABb38D570Faabb5"; // Use as test sale token

  const factory = await hre.ethers.getContractAt([
    "function creationFeeMON() view returns (uint256)",
    "function platformFee() view returns (uint256)",
    "function getTotalIDOs() view returns (uint256)",
    "function getAllIDOs() view returns (tuple(address,address,address,string,uint256,uint256,uint256,uint256,uint8,uint256,bool)[])",
    "function createIDO(string,address,address,uint256,uint256,uint256,uint256,uint256,uint8) payable returns (address)"
  ], IDO_FACTORY);

  // Check current state
  const creationFee = await factory.creationFeeMON();
  const platformFee = await factory.platformFee();
  const totalIDOs = await factory.getTotalIDOs();
  
  console.log("\n=== IDO Factory Info ===");
  console.log("Creation Fee:", hre.ethers.formatEther(creationFee), "MON");
  console.log("Platform Fee:", Number(platformFee) / 100, "%");
  console.log("Total IDOs:", totalIDOs.toString());

  // Check deployer balance
  const balance = await hre.ethers.provider.getBalance(deployer.address);
  console.log("\nDeployer Balance:", hre.ethers.formatEther(balance), "MON");

  if (balance < creationFee) {
    console.log("❌ Not enough MON for creation fee!");
    return;
  }

  // Create test IDO
  const now = Math.floor(Date.now() / 1000);
  const startTime = now + 300; // Start in 5 minutes
  const endTime = now + 86400 * 7; // End in 7 days

  console.log("\n=== Creating Test IDO ===");
  console.log("Name: Test IDO");
  console.log("Sale Token:", QUICK_TOKEN);
  console.log("Hard Cap: 10 MON");
  console.log("Soft Cap: 1 MON");
  console.log("Tokens For Sale: 100,000");
  console.log("Start:", new Date(startTime * 1000).toLocaleString());
  console.log("End:", new Date(endTime * 1000).toLocaleString());

  try {
    // Estimate gas first
    console.log("\nEstimating gas...");
    
    const tx = await factory.createIDO(
      "Test IDO",                    // name
      QUICK_TOKEN,                   // saleToken
      "0x0000000000000000000000000000000000000000", // paymentToken (native MON)
      hre.ethers.parseEther("10"),   // hardCap
      hre.ethers.parseEther("1"),    // softCap
      hre.ethers.parseEther("100000"), // tokensForSale
      startTime,
      endTime,
      0,                             // poolType (0 = PUBLIC)
      { 
        value: creationFee,
        gasLimit: 5000000  // Increased gas limit for contract deployment
      }
    );

    console.log("\n⏳ Tx sent:", tx.hash);
    console.log("Waiting for confirmation (may take up to 3 minutes on Monad)...");

    const receipt = await tx.wait();
    console.log("✅ IDO Created! Gas used:", receipt.gasUsed.toString());
    console.log("Status:", receipt.status === 1 ? "Success" : "Failed");

    // Get new IDO info
    const newTotalIDOs = await factory.getTotalIDOs();
    console.log("\nNew Total IDOs:", newTotalIDOs.toString());

    const allIDOs = await factory.getAllIDOs();
    if (allIDOs.length > 0) {
      const lastIDO = allIDOs[allIDOs.length - 1];
      console.log("\n=== New IDO Pool ===");
      console.log("Pool Address:", lastIDO[0]);
      console.log("Sale Token:", lastIDO[1]);
      console.log("Creator:", lastIDO[2]);
      console.log("Name:", lastIDO[3]);
    }

  } catch (error) {
    console.error("\n❌ Error creating IDO:", error.message);
    
    // Try to decode error
    if (error.reason) {
      console.error("Reason:", error.reason);
    }
    if (error.data) {
      console.error("Error data:", error.data);
    }
    
    // Check if it's a revert
    if (error.code === "CALL_EXCEPTION") {
      console.log("\nPossible causes:");
      console.log("1. Start time must be in the future");
      console.log("2. End time must be after start time");
      console.log("3. Soft cap must be <= hard cap");
      console.log("4. Token address must be valid ERC20");
    }
  }
}

main().catch(console.error);
