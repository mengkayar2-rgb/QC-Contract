const hre = require("hardhat");
const fs = require("fs");

async function main() {
    console.log("💧 Adding Liquidity to QuickSwap on Monad...\n");

    if (!fs.existsSync("./deployment-config.json")) {
        console.error("❌ deployment-config.json not found. Run deploy.js first.");
        process.exit(1);
    }

    const config = JSON.parse(fs.readFileSync("./deployment-config.json", "utf8"));
    const [deployer] = await hre.ethers.getSigners();
    
    console.log("👤 Provider:", deployer.address);
    console.log("📋 Router:", config.contracts.router);
    console.log("📋 WMON:", config.contracts.wmon);

    // Deploy a test token for liquidity
    console.log("\n📋 Deploying Test Token for LP...");
    const MockToken = await hre.ethers.getContractFactory("MockToken");
    const testToken = await MockToken.deploy("Test USD", "TUSD");
    await testToken.waitForDeployment();
    const testTokenAddress = await testToken.getAddress();
    console.log("✅ TUSD Token:", testTokenAddress);

    // Mint tokens
    await (await testToken.mint(deployer.address, hre.ethers.parseEther("100000"))).wait();
    console.log("✅ Minted 100,000 TUSD");

    // Approve router
    await (await testToken.approve(config.contracts.router, hre.ethers.parseEther("100000"))).wait();
    console.log("✅ TUSD approved for router");

    // Get router
    const router = await hre.ethers.getContractAt("UniswapV2Router02", config.contracts.router);

    // Add liquidity with ETH (MON)
    const tokenAmount = hre.ethers.parseEther("10000"); // 10,000 TUSD
    const ethAmount = hre.ethers.parseEther("10"); // 10 MON
    const deadline = Math.floor(Date.now() / 1000) + 3600;

    console.log("\n💧 Adding liquidity...");
    console.log("   TUSD:", hre.ethers.formatEther(tokenAmount));
    console.log("   MON:", hre.ethers.formatEther(ethAmount));

    try {
        const tx = await router.addLiquidityETH(
            testTokenAddress,
            tokenAmount,
            0, // amountTokenMin
            0, // amountETHMin
            deployer.address,
            deadline,
            { value: ethAmount }
        );
        
        const receipt = await tx.wait();
        console.log("✅ Liquidity added!");
        console.log("   Tx:", receipt.hash);

        // Get pair address
        const factory = await hre.ethers.getContractAt("UniswapV2Factory", config.contracts.factory);
        const pairAddress = await factory.getPair(testTokenAddress, config.contracts.wmon);
        console.log("   Pair:", pairAddress);

        // Save test token info
        config.testToken = {
            address: testTokenAddress,
            symbol: "TUSD",
            pair: pairAddress
        };
        fs.writeFileSync("./deployment-config.json", JSON.stringify(config, null, 2));
        console.log("\n✅ Config updated with test token info");

    } catch (error) {
        console.error("❌ Failed to add liquidity:", error.message);
    }
}

main()
    .then(() => process.exit(0))
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });
