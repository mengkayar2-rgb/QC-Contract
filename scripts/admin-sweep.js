/**
 * Admin Sweep - Emergency Withdrawal untuk Admin
 * 
 * Fungsi ini HANYA bisa dipanggil oleh owner contract.
 * Gunakan untuk menarik token/MON dari contract dalam keadaan darurat.
 * 
 * Usage: 
 *   npx hardhat run scripts/admin-sweep.js --network monadMainnet
 * 
 * PENTING: Pastikan PRIVATE_KEY di .env adalah admin key!
 */

const hre = require("hardhat");

// ============ CONFIGURATION ============
const STAKING_ADDRESS = "0x5ef9Ab66E17b2faF115181375f0d36693d903b2C";
const WMON_REWARD = "0x7A3aD02f5c56BAdFbaCd3774B64Ebe39781B0df9";

// Pilih action: 'sweep-token', 'sweep-native', atau 'check'
const ACTION = process.env.ACTION || 'check';

// Untuk sweep token, tentukan amount (dalam ether units)
const SWEEP_AMOUNT = process.env.AMOUNT || '0'; // '0' = sweep all

async function main() {
  console.log("=".repeat(60));
  console.log("🔐 ADMIN SWEEP - EMERGENCY WITHDRAWAL");
  console.log("=".repeat(60));

  const [signer] = await hre.ethers.getSigners();
  
  console.log(`\n📋 Configuration:`);
  console.log(`   Signer: ${signer.address}`);
  console.log(`   Staking Contract: ${STAKING_ADDRESS}`);
  console.log(`   Action: ${ACTION}`);

  // Connect to contract
  const MonadStaking = await hre.ethers.getContractFactory("MonadStaking");
  const staking = MonadStaking.attach(STAKING_ADDRESS);

  // Verify owner
  const owner = await staking.owner();
  console.log(`   Contract Owner: ${owner}`);
  
  if (owner.toLowerCase() !== signer.address.toLowerCase()) {
    console.error("\n❌ ERROR: You are not the owner!");
    console.log(`   Expected: ${owner}`);
    console.log(`   Got: ${signer.address}`);
    console.log("\n💡 Update PRIVATE_KEY di .env dengan admin private key:");
    console.log("   c34dfbd281212f5c71a6b3b873cf24ff8bdea7fd9c20bfeb628c8a35c978d8d7");
    process.exit(1);
  }

  console.log("   ✅ Owner verified!");

  // ERC20 ABI minimal
  const ERC20_ABI = [
    "function balanceOf(address) view returns (uint256)",
    "function symbol() view returns (string)",
  ];

  // Check balances
  const wMON = new hre.ethers.Contract(WMON_REWARD, ERC20_ABI, signer);
  const wmonBalance = await wMON.balanceOf(STAKING_ADDRESS);
  const nativeBalance = await hre.ethers.provider.getBalance(STAKING_ADDRESS);

  console.log(`\n💰 Contract Balances:`);
  console.log(`   wMON (Rewards): ${hre.ethers.formatEther(wmonBalance)} wMON`);
  console.log(`   Native MON (Staked): ${hre.ethers.formatEther(nativeBalance)} MON`);

  // Execute action
  if (ACTION === 'check') {
    console.log("\n📊 Check complete. No action taken.");
    console.log("\n💡 To sweep, run with:");
    console.log("   ACTION=sweep-token AMOUNT=100 npx hardhat run scripts/admin-sweep.js --network monadMainnet");
    console.log("   ACTION=sweep-native AMOUNT=10 npx hardhat run scripts/admin-sweep.js --network monadMainnet");
    return;
  }

  if (ACTION === 'sweep-token') {
    // Sweep wMON tokens
    let amount;
    if (SWEEP_AMOUNT === '0' || SWEEP_AMOUNT === 'all') {
      amount = wmonBalance;
      console.log(`\n📤 Sweeping ALL wMON: ${hre.ethers.formatEther(amount)}`);
    } else {
      amount = hre.ethers.parseEther(SWEEP_AMOUNT);
      console.log(`\n📤 Sweeping ${SWEEP_AMOUNT} wMON`);
    }

    if (amount === 0n) {
      console.log("   ⚠️ Nothing to sweep");
      return;
    }

    console.log("   Calling adminSweep...");
    const tx = await staking.adminSweep(WMON_REWARD, amount);
    console.log(`   Tx: ${tx.hash}`);
    await tx.wait();
    console.log("   ✅ Sweep complete!");

    const newBalance = await wMON.balanceOf(signer.address);
    console.log(`   Your new wMON balance: ${hre.ethers.formatEther(newBalance)}`);
  }

  if (ACTION === 'sweep-native') {
    // Sweep native MON
    let amount;
    if (SWEEP_AMOUNT === '0' || SWEEP_AMOUNT === 'all') {
      amount = nativeBalance;
      console.log(`\n📤 Sweeping ALL native MON: ${hre.ethers.formatEther(amount)}`);
    } else {
      amount = hre.ethers.parseEther(SWEEP_AMOUNT);
      console.log(`\n📤 Sweeping ${SWEEP_AMOUNT} MON`);
    }

    if (amount === 0n) {
      console.log("   ⚠️ Nothing to sweep");
      return;
    }

    // WARNING untuk native sweep
    console.log("\n⚠️  WARNING: Sweeping native MON will affect user stakes!");
    console.log("   Only do this in emergency situations.");
    
    console.log("   Calling adminSweepNative...");
    const tx = await staking.adminSweepNative(amount);
    console.log(`   Tx: ${tx.hash}`);
    await tx.wait();
    console.log("   ✅ Sweep complete!");

    const newBalance = await hre.ethers.provider.getBalance(signer.address);
    console.log(`   Your new MON balance: ${hre.ethers.formatEther(newBalance)}`);
  }
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Error:", error);
    process.exit(1);
  });
