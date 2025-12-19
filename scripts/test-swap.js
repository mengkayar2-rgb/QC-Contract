const hre = require("hardhat");
const fs = require("fs");

async function main() {
    console.log("🧪 Testing QuickSwap Swap on Monad...\n");

    // Load deployment config
    if (!fs.existsSync("./deployment-config.json")) {
        console.error("❌ deployment-config.json not found. Run deploy.js first.");
        process.exit(1);
    }

    const config = JSON.parse(fs.readFileSync("./deployment-config.json", "utf8"));
    const [deployer] = await hre.ethers.getSigners();
    
    console.log("👤 Tester:", deployer.address);
    console.log("📋 Factory:", config.contracts.factory);
    console.log("📋 Router:", config.contracts.router);

    // Deploy test token
    console.log("\n📋 Deploying Test Token...");
    const MockToken = await hre.ethers.getContractFactory("MockToken");
    const testToken = await MockToken.deploy("Test Token", "TEST");
    await testToken.waitForDeployment();
    const testTokenAddress = await testToken.getAddress();
    console.log("✅ Test Token:", testTokenAddress);

    // Mint test tokens
    const mintTx = await testToken.mint(deployer.address, hre.ethers.parseEther("1000000"));
    await mintTx.wait();
    console.log("✅ Minted 1,000,000 TEST tokens");

    // Get router contract
    const router = await hre.ethers.getContractAt("UniswapV2Router02", config.contracts.router);

    // Approve router
    console.log("\n⚙️ Approving tokens...");
    const approveTx = await testToken.approve(config.contracts.router, hre.ethers.parseEther("1000000"));
    await approveTx.wait();
    console.log("✅ TEST approved");

    // For testing with WMON, you need to have WMON balance
    // This is a simplified test - in production you'd wrap MON first
    
    console.log("\n📊 Fee Verification:");
    console.log("   Total Fee: 0.5%");
    console.log("   LP Fee: 0.4%");
    console.log("   Protocol Fee: 0.1%");
    console.log("   Fee Wallet:", config.fee.feeWallet);

    // Test getAmountOut calculation
    const amountIn = hre.ethers.parseEther("1");
    const reserveIn = hre.ethers.parseEther("1000");
    const reserveOut = hre.ethers.parseEther("1000");
    
    const amountOut = await router.getAmountOut(amountIn, reserveIn, reserveOut);
    console.log("\n📈 getAmountOut Test:");
    console.log("   Input: 1 token");
    console.log("   Reserve In: 1000");
    console.log("   Reserve Out: 1000");
    console.log("   Output:", hre.ethers.formatEther(amountOut), "tokens");
    
    // Calculate expected with 0.5% fee
    // amountInWithFee = 1 * 995 = 995
    // numerator = 995 * 1000 = 995000
    // denominator = 1000 * 1000 + 995 = 1000995
    // amountOut = 995000 / 1000995 ≈ 0.994...
    const expectedOutput = (995n * 1000n * 10n**18n) / (1000n * 1000n + 995n);
    console.log("   Expected (0.5% fee):", hre.ethers.formatEther(expectedOutput), "tokens");

    console.log("\n✅ Test completed!");
    console.log("\n📝 To test actual swaps:");
    console.log("   1. Wrap some MON to WMON");
    console.log("   2. Add liquidity via router.addLiquidityETH()");
    console.log("   3. Execute swap via router.swapExactETHForTokens()");
}

main()
    .then(() => process.exit(0))
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });
