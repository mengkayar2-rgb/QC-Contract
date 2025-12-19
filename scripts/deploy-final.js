const hre = require("hardhat");
const fs = require("fs");

// Contracts yang sudah deploy
const EXISTING = {
    factory: "0x5D36Bfea5074456d383e47F5b4df12186eD6e858",
    router: "0xa45cc7A52C5179BD24076994Ef253Eb1FB1A9929",
    quickToken: "0x6d42eFC8B2EC16cC61B47BfC2ABb38D570Faabb5"
};

async function main() {
    console.log("🔄 Final deployment step - MasterChef...");

    const [deployer] = await hre.ethers.getSigners();
    console.log("\n👤 Deployer:", deployer.address);

    const balance = await hre.ethers.provider.getBalance(deployer.address);
    console.log("💎 MON Balance:", hre.ethers.formatEther(balance), "MON");

    const FEE_WALLET = "0x6e28299f60ffA113389FFe096e6Eaf9357FC9d29";
    const WMON = "0x3bd359C1119dA7Da1D913D1C4D2B7c461115433A";

    console.log("\n✅ Existing contracts:");
    console.log("   Factory:", EXISTING.factory);
    console.log("   Router:", EXISTING.router);
    console.log("   QUICK:", EXISTING.quickToken);

    // Get QUICK Token contract
    const quickToken = await hre.ethers.getContractAt("QuickToken", EXISTING.quickToken);

    // 4. Deploy MasterChef
    console.log("\n📋 4. Deploying MasterChef...");
    const currentBlock = await hre.ethers.provider.getBlockNumber();
    const startBlock = currentBlock + 100;
    
    const MasterChef = await hre.ethers.getContractFactory("MasterChef");
    const masterChef = await MasterChef.deploy(
        EXISTING.quickToken,
        deployer.address,
        hre.ethers.parseEther("1"),
        startBlock,
        0
    );
    await masterChef.waitForDeployment();
    const masterChefAddress = await masterChef.getAddress();
    console.log("✅ MasterChef:", masterChefAddress);

    // 5. Transfer QUICK ownership
    console.log("\n⚙️ 5. Transferring QUICK ownership to MasterChef...");
    const transferTx = await quickToken.transferOwnership(masterChefAddress);
    await transferTx.wait();
    console.log("✅ QUICK ownership transferred");

    // 6. Get init code hash
    const factory = await hre.ethers.getContractAt("UniswapV2Factory", EXISTING.factory);
    const initCodeHash = await factory.INIT_CODE_PAIR_HASH();
    console.log("\n📝 Init Code Hash:", initCodeHash);

    // 7. Save config
    const config = {
        network: "Monad Mainnet",
        chainId: 143,
        fee: {
            total: "0.5%",
            lp: "0.4%",
            protocol: "0.1%",
            feeWallet: FEE_WALLET
        },
        contracts: {
            factory: EXISTING.factory,
            router: EXISTING.router,
            wmon: WMON,
            quickToken: EXISTING.quickToken,
            masterChef: masterChefAddress,
            initCodeHash: initCodeHash
        },
        timestamp: new Date().toISOString(),
        deployer: deployer.address,
        startBlock: startBlock
    };

    fs.writeFileSync("./deployment-config.json", JSON.stringify(config, null, 2));
    console.log("\n✅ Configuration saved to deployment-config.json");

    console.log("\n╔═══════════════════════════════════════════════════════════════╗");
    console.log("║  🎉 QUICKSWAP DEPLOYMENT COMPLETE - MONAD MAINNET             ║");
    console.log("╠═══════════════════════════════════════════════════════════════╣");
    console.log(`║  Factory:    ${EXISTING.factory}  ║`);
    console.log(`║  Router:     ${EXISTING.router}  ║`);
    console.log(`║  QUICK:      ${EXISTING.quickToken}  ║`);
    console.log(`║  MasterChef: ${masterChefAddress}  ║`);
    console.log(`║  WMON:       ${WMON}  ║`);
    console.log("╚═══════════════════════════════════════════════════════════════╝");
}

main()
    .then(() => process.exit(0))
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });
