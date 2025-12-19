const hre = require("hardhat");
const fs = require("fs");

async function main() {
    console.log("🚀 Starting QuickSwap deployment on Monad Mainnet...");
    console.log("📊 Fee Structure: 0.5% total (0.4% LP, 0.1% Protocol)");
    console.log("💰 Fee Wallet: 0x6e28299f60ffA113389FFe096e6Eaf9357FC9d29");

    const [deployer] = await hre.ethers.getSigners();
    console.log("\n👤 Deployer:", deployer.address);

    const balance = await hre.ethers.provider.getBalance(deployer.address);
    console.log("💎 MON Balance:", hre.ethers.formatEther(balance), "MON");

    const FEE_WALLET = process.env.FEE_WALLET || "0x6e28299f60ffA113389FFe096e6Eaf9357FC9d29";
    const WMON = process.env.WMON || "0x3bd359C1119dA7Da1D913D1C4D2B7c461115433A";

    // 1. Deploy Factory
    console.log("\n📋 1. Deploying Factory...");
    const Factory = await hre.ethers.getContractFactory("UniswapV2Factory");
    const factory = await Factory.deploy(deployer.address);
    await factory.waitForDeployment();
    const factoryAddress = await factory.getAddress();
    console.log("✅ Factory:", factoryAddress);

    // Verify feeTo is set correctly
    const feeTo = await factory.feeTo();
    console.log("   feeTo:", feeTo);

    // 2. Deploy Router
    await sleep(5000);
    console.log("\n📋 2. Deploying Router...");
    const Router = await hre.ethers.getContractFactory("UniswapV2Router02");
    const router = await Router.deploy(factoryAddress, WMON);
    await router.waitForDeployment();
    const routerAddress = await router.getAddress();
    console.log("✅ Router:", routerAddress);

    // 3. Deploy QUICK Token
    await sleep(5000);
    console.log("\n📋 3. Deploying QUICK Token...");
    const QuickToken = await hre.ethers.getContractFactory("QuickToken");
    const quickToken = await QuickToken.deploy(
        hre.ethers.parseEther("1000000"), // 1M total supply
        deployer.address
    );
    await quickToken.waitForDeployment();
    const quickAddress = await quickToken.getAddress();
    console.log("✅ QUICK Token:", quickAddress);

    // 4. Deploy MasterChef
    await sleep(5000);
    console.log("\n📋 4. Deploying MasterChef...");
    const currentBlock = await hre.ethers.provider.getBlockNumber();
    const startBlock = currentBlock + 100;
    
    const MasterChef = await hre.ethers.getContractFactory("MasterChef");
    const masterChef = await MasterChef.deploy(
        quickAddress,
        deployer.address,
        hre.ethers.parseEther("1"), // 1 QUICK per block
        startBlock,
        0 // no bonus end
    );
    await masterChef.waitForDeployment();
    const masterChefAddress = await masterChef.getAddress();
    console.log("✅ MasterChef:", masterChefAddress);

    // 5. Transfer QUICK ownership to MasterChef
    console.log("\n⚙️ 5. Configuring MasterChef...");
    const transferTx = await quickToken.transferOwnership(masterChefAddress);
    await transferTx.wait();
    console.log("✅ QUICK ownership transferred to MasterChef");

    // 6. Get init code hash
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
            factory: factoryAddress,
            router: routerAddress,
            wmon: WMON,
            quickToken: quickAddress,
            masterChef: masterChefAddress,
            initCodeHash: initCodeHash
        },
        verification: {
            sourcify: "https://monadvision.com",
            explorer: "https://mainnet.monadexplorer.com"
        },
        timestamp: new Date().toISOString(),
        deployer: deployer.address,
        startBlock: startBlock
    };

    fs.writeFileSync("./deployment-config.json", JSON.stringify(config, null, 2));
    console.log("\n✅ Configuration saved to deployment-config.json");

    // 8. Verify contracts
    console.log("\n⏳ Waiting 30 seconds for block propagation...");
    await sleep(30000);

    console.log("\n🔍 Verifying contracts on Sourcify...");
    try {
        await hre.run("sourcify:verify", {
            address: factoryAddress
        });
        console.log("✅ Factory verified");
    } catch(e) {
        console.log("⚠️ Factory verification:", e.message);
    }

    try {
        await hre.run("sourcify:verify", {
            address: routerAddress
        });
        console.log("✅ Router verified");
    } catch(e) {
        console.log("⚠️ Router verification:", e.message);
    }

    // Print summary
    console.log("\n╔═══════════════════════════════════════════════════════════════╗");
    console.log("║  QUICKSWAP DEPLOYMENT SUMMARY - MONAD MAINNET                 ║");
    console.log("╠═══════════════════════════════════════════════════════════════╣");
    console.log("║  Fee Structure: 0.5% total (0.4% LP | 0.1% Protocol)          ║");
    console.log("║  Protocol Wallet: 0x6e28299f60ffA113389FFe096e6Eaf9357FC9d29  ║");
    console.log("╠═══════════════════════════════════════════════════════════════╣");
    console.log(`║  Factory:    ${factoryAddress}  ║`);
    console.log(`║  Router:     ${routerAddress}  ║`);
    console.log(`║  QUICK:      ${quickAddress}  ║`);
    console.log(`║  MasterChef: ${masterChefAddress}  ║`);
    console.log(`║  WMON:       ${WMON}  ║`);
    console.log("╠═══════════════════════════════════════════════════════════════╣");
    console.log("║  Next Steps:                                                  ║");
    console.log("║  1. Deploy Subgraph                                           ║");
    console.log("║  2. Deploy Frontend                                           ║");
    console.log("║  3. Add initial liquidity                                     ║");
    console.log("║  4. Test swap & farm                                          ║");
    console.log("╚═══════════════════════════════════════════════════════════════╝");
}

function sleep(ms) {
    return new Promise(resolve => setTimeout(resolve, ms));
}

main()
    .then(() => process.exit(0))
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });
