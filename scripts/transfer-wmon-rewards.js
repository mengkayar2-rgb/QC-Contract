/**
 * Transfer wMON ke MonadStaking Contract untuk Rewards
 * 
 * Usage: npx hardhat run scripts/transfer-wmon-rewards.js --network monadMainnet
 */

const hre = require("hardhat");

// Minimal ERC20 ABI
const ERC20_ABI = [
  "function balanceOf(address) view returns (uint256)",
  "function transfer(address to, uint256 amount) returns (bool)",
  "function symbol() view returns (string)",
  "function decimals() view returns (uint8)"
];

async function main() {
  console.log("=".repeat(60));
  console.log("💰 TRANSFER wMON TO STAKING CONTRACT");
  console.log("=".repeat(60));

  const STAKING_ADDRESS = "0x5ef9Ab66E17b2faF115181375f0d36693d903b2C";
  const WMON_ADDRESS = "0x7A3aD02f5c56BAdFbaCd3774B64Ebe39781B0df9";
  
  // Amount to transfer (adjust as needed)
  const TRANSFER_AMOUNT = hre.ethers.parseEther("1000"); // 1000 wMON

  const [signer] = await hre.ethers.getSigners();
  
  console.log(`\n📋 Configuration:`);
  console.log(`   Signer: ${signer.address}`);
  console.log(`   Staking Contract: ${STAKING_ADDRESS}`);
  console.log(`   wMON Token: ${WMON_ADDRESS}`);
  console.log(`   Transfer Amount: ${hre.ethers.formatEther(TRANSFER_AMOUNT)} wMON`);

  // Connect to wMON
  const wMON = new hre.ethers.Contract(WMON_ADDRESS, ERC20_ABI, signer);

  // Check balances
  const signerBalance = await wMON.balanceOf(signer.address);
  const contractBalance = await wMON.balanceOf(STAKING_ADDRESS);

  console.log(`\n💵 Current Balances:`);
  console.log(`   Your wMON: ${hre.ethers.formatEther(signerBalance)}`);
  console.log(`   Contract wMON: ${hre.ethers.formatEther(contractBalance)}`);

  if (signerBalance < TRANSFER_AMOUNT) {
    console.log(`\n❌ Insufficient wMON balance!`);
    console.log(`   Need: ${hre.ethers.formatEther(TRANSFER_AMOUNT)}`);
    console.log(`   Have: ${hre.ethers.formatEther(signerBalance)}`);
    process.exit(1);
  }

  // Transfer
  console.log(`\n📤 Transferring ${hre.ethers.formatEther(TRANSFER_AMOUNT)} wMON...`);
  const tx = await wMON.transfer(STAKING_ADDRESS, TRANSFER_AMOUNT);
  console.log(`   Tx: ${tx.hash}`);
  await tx.wait();

  // Verify
  const newContractBalance = await wMON.balanceOf(STAKING_ADDRESS);
  console.log(`\n✅ Transfer complete!`);
  console.log(`   Contract wMON: ${hre.ethers.formatEther(newContractBalance)}`);

  // Calculate reward duration
  const rewardPerSecond = hre.ethers.parseEther("0.0001");
  const durationSeconds = newContractBalance / rewardPerSecond;
  const durationDays = Number(durationSeconds) / 86400;
  
  console.log(`\n📊 Reward Estimation:`);
  console.log(`   Reward Rate: 0.0001 wMON/second`);
  console.log(`   Duration: ~${durationDays.toFixed(1)} days of rewards`);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Error:", error);
    process.exit(1);
  });
