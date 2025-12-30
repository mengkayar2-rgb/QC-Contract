const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("═".repeat(60));
  console.log("⚙️ SETTING UP TIER CONTRACT IN IDO FACTORY");
  console.log("═".repeat(60));
  
  const IDO_FACTORY = "0xAC5b803B9384053F89d7528ec500a154384A85Ed";
  const TIER_STAKING = "0x0D2e15c7b637F59E8D01ED5Ae4DEf1390D45f644";
  
  console.log("IDOFactory:", IDO_FACTORY);
  console.log("TierStaking:", TIER_STAKING);
  console.log("");

  // Get factory contract
  const factory = await hre.ethers.getContractAt("IDOFactory", IDO_FACTORY);
  
  // Set tier contract
  console.log("📝 Setting tier contract...");
  const tx = await factory.setTierContract(TIER_STAKING);
  await tx.wait();
  console.log("✅ Tier contract set!");
  console.log("   Tx:", tx.hash);
  
  // Verify
  const tierContract = await factory.tierContract();
  console.log("   Verified:", tierContract);
  
  console.log("");
  console.log("═".repeat(60));
  console.log("🎉 SETUP COMPLETE");
  console.log("═".repeat(60));
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
