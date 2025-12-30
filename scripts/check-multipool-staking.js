const hre = require("hardhat");

const MULTIPOOL_STAKING = "0xf9970CaEDa74C8372BdA4E7f8831E362A972fCe7";
const GMONIC_STAKE = "0xE60F34d23A15B3bB21a60Db26955002F18ef7777";
const GMONIC_REWARD = "0x8002f04f9BDAE352eA3155B8Da985319c225dc75";

async function main() {
  console.log("=".repeat(60));
  console.log("🔍 CHECKING MULTIPOOL STAKING CONTRACT");
  console.log("=".repeat(60));
  
  const staking = await hre.ethers.getContractAt("MultiPoolStaking", MULTIPOOL_STAKING);
  
  // Basic info
  const rewardToken = await staking.REWARD_TOKEN();
  const rewardPerBlock = await staking.rewardPerBlock();
  const startBlock = await staking.startBlock();
  const totalAllocPoint = await staking.totalAllocPoint();
  const poolLength = await staking.poolLength();
  const currentBlock = await hre.ethers.provider.getBlockNumber();
  
  console.log("\n📋 Contract Info:");
  console.log("   Address:", MULTIPOOL_STAKING);
  console.log("   Reward Token:", rewardToken);
  console.log("   Reward Per Block:", hre.ethers.formatEther(rewardPerBlock), "gMONIC");
  console.log("   Start Block:", startBlock.toString());
  console.log("   Current Block:", currentBlock);
  console.log("   Mining Started:", currentBlock >= startBlock ? "✅ YES" : "❌ NO (waiting)");
  console.log("   Total Alloc Point:", totalAllocPoint.toString());
  console.log("   Pool Count:", poolLength.toString());
  
  // Check pool info
  if (poolLength > 0) {
    console.log("\n📊 Pool 0 Info:");
    const poolInfo = await staking.poolInfo(0);
    console.log("   Staking Token:", poolInfo[0]);
    console.log("   Alloc Point:", poolInfo[1].toString());
    console.log("   Last Reward Block:", poolInfo[2].toString());
    console.log("   Acc Reward Per Share:", poolInfo[3].toString());
    console.log("   Total Staked:", hre.ethers.formatEther(poolInfo[4]), "gMONIC");
  }
  
  // Check reward token balance in contract
  const rewardTokenContract = await hre.ethers.getContractAt("@openzeppelin/contracts/token/ERC20/IERC20.sol:IERC20", GMONIC_REWARD);
  const rewardBalance = await rewardTokenContract.balanceOf(MULTIPOOL_STAKING);
  console.log("\n💰 Reward Token Balance in Contract:");
  console.log("   gMONIC:", hre.ethers.formatEther(rewardBalance));
  
  if (rewardBalance === 0n) {
    console.log("\n⚠️  WARNING: No reward tokens in contract!");
    console.log("   Users won't receive rewards until you transfer gMONIC to:", MULTIPOOL_STAKING);
  }
  
  // Calculate APR
  const totalStaked = poolLength > 0 ? (await staking.poolInfo(0))[4] : 0n;
  if (totalStaked > 0n) {
    const blocksPerYear = 15768000n; // ~2 sec per block
    const yearlyReward = rewardPerBlock * blocksPerYear;
    const apr = (Number(hre.ethers.formatEther(yearlyReward)) / Number(hre.ethers.formatEther(totalStaked))) * 100;
    console.log("\n📈 APR Calculation:");
    console.log("   Yearly Reward:", hre.ethers.formatEther(yearlyReward), "gMONIC");
    console.log("   Total Staked:", hre.ethers.formatEther(totalStaked), "gMONIC");
    console.log("   APR:", apr.toFixed(2) + "%");
  } else {
    console.log("\n📈 APR: Cannot calculate (no stakes yet)");
  }
  
  console.log("\n" + "=".repeat(60));
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("Error:", error);
    process.exit(1);
  });
