const hre = require("hardhat");
const { ethers } = hre;

const FACTORY_ADDRESS = "0x5D36Bfea5074456d383e47F5b4df12186eD6e858";
const EXPECTED_HASH = "0xc5046c562153e8288204e770fc7fec0968c4fb899ad6d483cec04005fa165600";

const FACTORY_ABI = [
  "function INIT_CODE_PAIR_HASH() external pure returns (bytes32)"
];

async function main() {
  console.log("═══ INIT_CODE_HASH Verification ═══\n");
  
  const factory = new ethers.Contract(FACTORY_ADDRESS, FACTORY_ABI, ethers.provider);
  
  try {
    const onChainHash = await factory.INIT_CODE_PAIR_HASH();
    
    console.log("On-chain INIT_CODE_HASH:", onChainHash);
    console.log("Expected INIT_CODE_HASH:", EXPECTED_HASH);
    
    if (onChainHash.toLowerCase() === EXPECTED_HASH.toLowerCase()) {
      console.log("\n✅ MATCH - INIT_CODE_HASH is correct!");
      return { match: true, hash: onChainHash };
    } else {
      console.log("\n❌ MISMATCH - Update configs with:", onChainHash);
      return { match: false, expected: EXPECTED_HASH, actual: onChainHash };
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
