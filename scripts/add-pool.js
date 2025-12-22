// Script to add LP pool to MasterChef
const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("Adding pool with account:", deployer.address);

  // Contract addresses
  const MASTERCHEF = "0x1CF67a6Ac3E049E78E6BC22642126C6AB8511d03";
  const LP_TOKEN = "0xcf4dc3db3223ee91ff52da4e110ba8abfb943843"; // WMON/QUICK LP

  // MasterChef ABI (minimal)
  const masterChefABI = [
    "function poolLength() external view returns (uint256)",
    "function poolInfo(uint256) external view returns (address lpToken, uint256 allocPoint, uint256 lastRewardBlock, uint256 accQuickPerShare)",
    "function add(uint256 _allocPoint, address _lpToken, bool _withUpdate) external",
    "function devaddr() external view returns (address)",
    "function totalAllocPoint() external view returns (uint256)",
    "function startBlock() external view returns (uint256)",
    "function quickPerBlock() external view returns (uint256)",
  ];

  const masterChef = new hre.ethers.Contract(MASTERCHEF, masterChefABI, deployer);

  // Check current state
  console.log("\n=== Current MasterChef State ===");
  
  try {
    const devAddr = await masterChef.devaddr();
    console.log("Dev Address:", devAddr);
    console.log("Deployer Address:", deployer.address);
    console.log("Is deployer dev?:", devAddr.toLowerCase() === deployer.address.toLowerCase());
  } catch (e) {
    console.log("Error getting devaddr:", e.message);
  }

  try {
    const poolLength = await masterChef.poolLength();
    console.log("Pool Length:", poolLength.toString());

    if (poolLength > 0) {
      console.log("\n=== Existing Pools ===");
      for (let i = 0; i < poolLength; i++) {
        const pool = await masterChef.poolInfo(i);
        console.log(`Pool ${i}:`, {
          lpToken: pool.lpToken,
          allocPoint: pool.allocPoint.toString(),
          lastRewardBlock: pool.lastRewardBlock.toString(),
        });
      }
    }
  } catch (e) {
    console.log("Error getting pool info:", e.message);
  }

  try {
    const totalAlloc = await masterChef.totalAllocPoint();
    console.log("Total Alloc Point:", totalAlloc.toString());
  } catch (e) {
    console.log("Error getting totalAllocPoint:", e.message);
  }

  try {
    const startBlock = await masterChef.startBlock();
    console.log("Start Block:", startBlock.toString());
  } catch (e) {
    console.log("Error getting startBlock:", e.message);
  }

  try {
    const quickPerBlock = await masterChef.quickPerBlock();
    console.log("QUICK Per Block:", hre.ethers.formatEther(quickPerBlock));
  } catch (e) {
    console.log("Error getting quickPerBlock:", e.message);
  }

  // Check if pool already exists
  const poolLength = await masterChef.poolLength();
  let poolExists = false;
  
  for (let i = 0; i < poolLength; i++) {
    const pool = await masterChef.poolInfo(i);
    if (pool.lpToken.toLowerCase() === LP_TOKEN.toLowerCase()) {
      console.log(`\n✅ Pool for LP ${LP_TOKEN} already exists at pid ${i}`);
      poolExists = true;
      break;
    }
  }

  if (!poolExists) {
    console.log("\n🚀 Adding new pool...");
    console.log("LP Token:", LP_TOKEN);
    console.log("Alloc Point: 1000");
    
    try {
      const tx = await masterChef.add(
        1000,           // allocPoint
        LP_TOKEN,       // lpToken address
        false,          // withUpdate (false for first pool)
        { gasLimit: 500000 }
      );
      
      console.log("Transaction sent:", tx.hash);
      const receipt = await tx.wait();
      console.log("✅ Pool added successfully!");
      console.log("Gas used:", receipt.gasUsed.toString());
      
      // Verify
      const newPoolLength = await masterChef.poolLength();
      console.log("New Pool Length:", newPoolLength.toString());
      
      const newPool = await masterChef.poolInfo(newPoolLength - 1n);
      console.log("New Pool Info:", {
        lpToken: newPool.lpToken,
        allocPoint: newPool.allocPoint.toString(),
      });
    } catch (e) {
      console.error("❌ Failed to add pool:", e.message);
      if (e.message.includes("dev: wut?")) {
        console.log("\n⚠️ Only the dev address can add pools!");
        console.log("Current dev:", await masterChef.devaddr());
        console.log("Your address:", deployer.address);
      }
    }
  }
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
