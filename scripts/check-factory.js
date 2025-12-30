const hre = require("hardhat");

async function main() {
  const IDO_FACTORY = "0xAC5b803B9384053F89d7528ec500a154384A85Ed";
  
  console.log("Checking IDO Factory at:", IDO_FACTORY);
  
  // Check if contract exists
  const code = await hre.ethers.provider.getCode(IDO_FACTORY);
  console.log("Contract code length:", code.length);
  console.log("Has code:", code !== "0x");

  if (code === "0x") {
    console.log("❌ No contract at this address!");
    return;
  }

  // Try to read basic info
  const factory = await hre.ethers.getContractAt([
    "function owner() view returns (address)",
    "function creationFeeMON() view returns (uint256)",
    "function platformFee() view returns (uint256)",
    "function feeRecipient() view returns (address)",
    "function getTotalIDOs() view returns (uint256)",
    "function tierContract() view returns (address)"
  ], IDO_FACTORY);

  try {
    const owner = await factory.owner();
    console.log("\nOwner:", owner);
    
    const creationFee = await factory.creationFeeMON();
    console.log("Creation Fee:", hre.ethers.formatEther(creationFee), "MON");
    
    const platformFee = await factory.platformFee();
    console.log("Platform Fee:", Number(platformFee), "basis points");
    
    const feeRecipient = await factory.feeRecipient();
    console.log("Fee Recipient:", feeRecipient);
    
    const totalIDOs = await factory.getTotalIDOs();
    console.log("Total IDOs:", totalIDOs.toString());

    const tierContract = await factory.tierContract();
    console.log("Tier Contract:", tierContract);

  } catch (error) {
    console.error("Error reading contract:", error.message);
  }
}

main().catch(console.error);
