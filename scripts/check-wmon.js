const hre = require("hardhat");
const { ethers } = hre;

const ROUTER_ADDRESS = "0xa45cc7A52C5179BD24076994Ef253Eb1FB1A9929";
const EXPECTED_WMON = "0x3bd359C1119dA7Da1D913D1C4D2B7c461115433A";

const ROUTER_ABI = [
  "function WETH() external view returns (address)",
  "function factory() external view returns (address)"
];

async function main() {
  console.log("═══ WMON Address Verification ═══\n");
  
  const router = new ethers.Contract(ROUTER_ADDRESS, ROUTER_ABI, ethers.provider);
  
  try {
    const wmonAddress = await router.WETH();
    const factoryAddress = await router.factory();
    
    console.log("Router address:", ROUTER_ADDRESS);
    console.log("Router.WETH() (WMON):", wmonAddress);
    console.log("Router.factory():", factoryAddress);
    console.log("\nExpected WMON:", EXPECTED_WMON);
    
    if (wmonAddress.toLowerCase() === EXPECTED_WMON.toLowerCase()) {
      console.log("\n✅ MATCH - WMON address is correct!");
      return { match: true, wmon: wmonAddress, factory: factoryAddress };
    } else {
      console.log("\n❌ MISMATCH - Router needs redeployment!");
      console.log("Expected:", EXPECTED_WMON);
      console.log("Actual:", wmonAddress);
      return { match: false, expected: EXPECTED_WMON, actual: wmonAddress };
    }
  } catch (e) {
    console.log("❌ Error:", e.message);
    return { error: e.message };
  }
}

main()
  .then((result) => {
    process.exit(result.match ? 0 : 1);
  })
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
