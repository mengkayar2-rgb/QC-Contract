// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title MultiPoolStaking
 * @dev Stake gMONIC, earn gMONIC with 7-day lock period
 * @notice Multi-pool staking dengan dual-token support (stake & reward bisa beda address)
 * 
 * Features:
 * - Single Contract, Multi Pool
 * - 7-Day Lock untuk withdraw dan claim
 * - Per-block reward distribution dengan allocation points
 * - Emergency withdrawal (admin dan user)
 * 
 * Tokens:
 * - Stake: gMONIC (0xE60F34d23A15B3bB21a60Db26955002F18ef7777)
 * - Reward: gMONIC (0x8002f04f9BDAE352eA3155B8Da985319c225dc75)
 */
contract MultiPoolStaking is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    // ========== STRUCTS ==========
    
    struct PoolInfo {
        IERC20 stakingToken;        // Token yang di-stake
        uint256 allocPoint;         // Allocation point - weight pool
        uint256 lastRewardBlock;    // Last block reward distribution
        uint256 accRewardPerShare;  // Accumulated reward per share (1e12)
        uint256 totalStaked;        // Total staked in pool
    }

    struct UserInfo {
        uint256 amount;             // Staked amount
        uint256 rewardDebt;         // Reward debt
        uint256 depositTime;        // Block.timestamp saat deposit
        uint256 lastClaimTime;      // Block.timestamp saat claim terakhir
    }

    // ========== CONSTANTS & STATE ==========
    
    /// @notice Reward token (gMONIC earn)
    IERC20 public immutable REWARD_TOKEN;
    
    /// @notice Reward per block (adjustable)
    uint256 public rewardPerBlock;
    
    /// @notice Bonus multiplier
    uint256 public constant BONUS_MULTIPLIER = 1;
    
    /// @notice Precision factor untuk accRewardPerShare
    uint256 private constant PRECISION = 1e12;
    
    /// @notice Minimum lock period: 7 days = 604800 seconds
    uint256 public constant MIN_LOCK_PERIOD = 604800;
    
    /// @notice Pool data
    PoolInfo[] public poolInfo;
    
    /// @notice User data: poolId => userAddress => UserInfo
    mapping(uint256 => mapping(address => UserInfo)) public userInfo;
    
    /// @notice Total allocation points
    uint256 public totalAllocPoint = 0;
    
    /// @notice Start block untuk reward mining
    uint256 public startBlock;

    // ========== EVENTS ==========
    
    event Deposit(address indexed user, uint256 indexed pid, uint256 amount);
    event Withdraw(address indexed user, uint256 indexed pid, uint256 amount);
    event ClaimReward(address indexed user, uint256 indexed pid, uint256 amount);
    event EmergencyWithdraw(address indexed user, uint256 indexed pid, uint256 amount);
    event EmergencyWithdrawAll(uint256 indexed pid, uint256 amount, address indexed admin);
    event PoolAdded(uint256 indexed pid, address indexed stakingToken, uint256 allocPoint);
    event RewardPerBlockUpdated(uint256 oldRate, uint256 newRate);
    event PoolAllocPointUpdated(uint256 indexed pid, uint256 oldAllocPoint, uint256 newAllocPoint);

    // ========== CONSTRUCTOR ==========
    
    /**
     * @dev Constructor
     * @param _rewardToken Address token reward (gMONIC)
     * @param _rewardPerBlock Reward per block
     * @param _startBlock Block mulai mining reward
     */
    constructor(
        IERC20 _rewardToken,
        uint256 _rewardPerBlock,
        uint256 _startBlock
    ) {
        require(address(_rewardToken) != address(0), "Invalid reward token");
        REWARD_TOKEN = _rewardToken;
        rewardPerBlock = _rewardPerBlock;
        startBlock = _startBlock;
    }

    // ========== ADMIN FUNCTIONS ==========
    
    /**
     * @notice Add new staking pool
     * @param _allocPoint Allocation point (weight)
     * @param _stakingToken Token yang bisa di-stake
     * @param _withUpdate Update semua pool jika true
     */
    function addPool(
        uint256 _allocPoint, 
        IERC20 _stakingToken, 
        bool _withUpdate
    ) external onlyOwner {
        require(address(_stakingToken) != address(0), "Invalid staking token");
        
        if (_withUpdate) {
            massUpdatePools();
        }
        
        uint256 lastRewardBlock = block.number > startBlock ? block.number : startBlock;
        totalAllocPoint += _allocPoint;
        
        poolInfo.push(PoolInfo({
            stakingToken: _stakingToken,
            allocPoint: _allocPoint,
            lastRewardBlock: lastRewardBlock,
            accRewardPerShare: 0,
            totalStaked: 0
        }));
        
        emit PoolAdded(poolInfo.length - 1, address(_stakingToken), _allocPoint);
    }

    /**
     * @notice Update reward rate per block
     * @param _rewardPerBlock New reward per block
     */
    function setRewardPerBlock(uint256 _rewardPerBlock) external onlyOwner {
        massUpdatePools();
        uint256 oldRate = rewardPerBlock;
        rewardPerBlock = _rewardPerBlock;
        emit RewardPerBlockUpdated(oldRate, _rewardPerBlock);
    }

    /**
     * @notice Update allocation point untuk pool tertentu
     * @param _pid Pool ID
     * @param _allocPoint New allocation point
     * @param _withUpdate Update semua pool jika true
     */
    function setPoolAllocPoint(
        uint256 _pid, 
        uint256 _allocPoint, 
        bool _withUpdate
    ) external onlyOwner {
        require(_pid < poolInfo.length, "Invalid pool ID");
        
        if (_withUpdate) {
            massUpdatePools();
        }
        
        uint256 oldAllocPoint = poolInfo[_pid].allocPoint;
        totalAllocPoint = totalAllocPoint - oldAllocPoint + _allocPoint;
        poolInfo[_pid].allocPoint = _allocPoint;
        
        emit PoolAllocPointUpdated(_pid, oldAllocPoint, _allocPoint);
    }

    /**
     * @notice DANGER: Withdraw SEMUA token dari pool ke admin
     * @dev Hanya gunakan saat emergency exploit
     * @param _pid Pool ID
     */
    function emergencyWithdrawAll(uint256 _pid) external onlyOwner nonReentrant {
        require(_pid < poolInfo.length, "Invalid pool ID");
        PoolInfo storage pool = poolInfo[_pid];
        
        uint256 totalBalance = pool.totalStaked;
        require(totalBalance > 0, "No tokens in pool");
        
        // Reset pool (user funds hilang)
        pool.totalStaked = 0;
        
        // Transfer semua ke admin
        pool.stakingToken.safeTransfer(owner(), totalBalance);
        
        emit EmergencyWithdrawAll(_pid, totalBalance, owner());
    }

    /**
     * @notice Update start block (hanya sebelum mining dimulai)
     * @param _startBlock New start block
     */
    function setStartBlock(uint256 _startBlock) external onlyOwner {
        require(block.number < startBlock, "Mining already started");
        startBlock = _startBlock;
    }

    /**
     * @notice Withdraw reward token yang tersisa (untuk admin)
     * @param _amount Amount to withdraw
     */
    function withdrawRewardToken(uint256 _amount) external onlyOwner {
        uint256 balance = REWARD_TOKEN.balanceOf(address(this));
        require(_amount <= balance, "Insufficient reward balance");
        REWARD_TOKEN.safeTransfer(owner(), _amount);
    }


    // ========== USER FUNCTIONS ==========
    
    /**
     * @notice Deposit staking tokens
     * @dev Auto-claim pending reward jika ada stake sebelumnya
     * @param _pid Pool ID
     * @param _amount Amount in wei
     */
    function deposit(uint256 _pid, uint256 _amount) external nonReentrant {
        require(_amount > 0, "Amount must be > 0");
        require(_pid < poolInfo.length, "Invalid pool ID");
        
        PoolInfo storage pool = poolInfo[_pid];
        UserInfo storage user = userInfo[_pid][msg.sender];
        
        updatePool(_pid);
        
        // Claim pending reward jika ada stake sebelumnya
        if (user.amount > 0) {
            uint256 pending = (user.amount * pool.accRewardPerShare / PRECISION) - user.rewardDebt;
            if (pending > 0) {
                safeRewardTransfer(msg.sender, pending);
                emit ClaimReward(msg.sender, _pid, pending);
            }
        }
        
        // Transfer token dari user
        pool.stakingToken.safeTransferFrom(msg.sender, address(this), _amount);
        
        // Update user state
        user.amount += _amount;
        user.depositTime = block.timestamp; // Reset lock
        user.lastClaimTime = block.timestamp; // Reset claim lock
        user.rewardDebt = user.amount * pool.accRewardPerShare / PRECISION;
        
        pool.totalStaked += _amount;
        
        emit Deposit(msg.sender, _pid, _amount);
    }

    /**
     * @notice Withdraw staking tokens
     * @dev LOCK: Minimal 7 hari sejak deposit terakhir
     * @param _pid Pool ID
     * @param _amount Amount in wei
     */
    function withdraw(uint256 _pid, uint256 _amount) external nonReentrant {
        require(_amount > 0, "Amount must be > 0");
        require(_pid < poolInfo.length, "Invalid pool ID");
        
        PoolInfo storage pool = poolInfo[_pid];
        UserInfo storage user = userInfo[_pid][msg.sender];
        
        require(user.amount >= _amount, "Insufficient balance");
        
        // ===== LOCK CHECK =====
        require(
            block.timestamp >= user.depositTime + MIN_LOCK_PERIOD, 
            "Withdraw: 7-day lock not passed"
        );
        
        updatePool(_pid);
        
        // Claim pending reward
        uint256 pending = (user.amount * pool.accRewardPerShare / PRECISION) - user.rewardDebt;
        if (pending > 0) {
            safeRewardTransfer(msg.sender, pending);
            emit ClaimReward(msg.sender, _pid, pending);
        }
        
        // Update user state
        user.amount -= _amount;
        user.rewardDebt = user.amount * pool.accRewardPerShare / PRECISION;
        
        pool.totalStaked -= _amount;
        
        // Return tokens
        pool.stakingToken.safeTransfer(msg.sender, _amount);
        
        emit Withdraw(msg.sender, _pid, _amount);
    }

    /**
     * @notice Claim reward saja (tanpa withdraw)
     * @dev LOCK: Minimal 7 hari sejak deposit/claim terakhir
     * @param _pid Pool ID
     */
    function claimReward(uint256 _pid) external nonReentrant {
        require(_pid < poolInfo.length, "Invalid pool ID");
        
        PoolInfo storage pool = poolInfo[_pid];
        UserInfo storage user = userInfo[_pid][msg.sender];
        
        require(user.amount > 0, "No stake found");
        
        // ===== CLAIM LOCK CHECK =====
        require(
            block.timestamp >= user.lastClaimTime + MIN_LOCK_PERIOD, 
            "Claim: 7-day lock not passed"
        );
        
        updatePool(_pid);
        
        uint256 pending = (user.amount * pool.accRewardPerShare / PRECISION) - user.rewardDebt;
        require(pending > 0, "No pending reward");
        
        // Update last claim time
        user.lastClaimTime = block.timestamp;
        user.rewardDebt = user.amount * pool.accRewardPerShare / PRECISION;
        
        safeRewardTransfer(msg.sender, pending);
        
        emit ClaimReward(msg.sender, _pid, pending);
    }

    /**
     * @notice Emergency withdraw tanpa reward (bypass lock)
     * @dev User kehilangan reward yang pending
     * @param _pid Pool ID
     */
    function emergencyWithdraw(uint256 _pid) external nonReentrant {
        require(_pid < poolInfo.length, "Invalid pool ID");
        
        PoolInfo storage pool = poolInfo[_pid];
        UserInfo storage user = userInfo[_pid][msg.sender];
        
        uint256 amount = user.amount;
        require(amount > 0, "No stake to withdraw");
        
        // Forfeit reward
        user.amount = 0;
        user.rewardDebt = 0;
        user.depositTime = 0;
        user.lastClaimTime = 0;
        
        pool.totalStaked -= amount;
        
        pool.stakingToken.safeTransfer(msg.sender, amount);
        
        emit EmergencyWithdraw(msg.sender, _pid, amount);
    }

    // ========== VIEW FUNCTIONS ==========
    
    /**
     * @notice Lihat pending reward user
     * @param _pid Pool ID
     * @param _user User address
     * @return Pending reward amount
     */
    function pendingReward(uint256 _pid, address _user) external view returns (uint256) {
        require(_pid < poolInfo.length, "Invalid pool ID");
        
        PoolInfo memory pool = poolInfo[_pid];
        UserInfo memory user = userInfo[_pid][_user];
        
        if (user.amount == 0) return 0;
        
        uint256 accRewardPerShare = pool.accRewardPerShare;
        uint256 lpSupply = pool.totalStaked;
        
        if (block.number > pool.lastRewardBlock && lpSupply > 0 && totalAllocPoint > 0) {
            uint256 multiplier = getMultiplier(pool.lastRewardBlock, block.number);
            uint256 reward = (multiplier * rewardPerBlock * pool.allocPoint) / totalAllocPoint;
            accRewardPerShare += (reward * PRECISION) / lpSupply;
        }
        
        return (user.amount * accRewardPerShare / PRECISION) - user.rewardDebt;
    }

    /**
     * @notice Get jumlah pool
     * @return Pool count
     */
    function poolLength() external view returns (uint256) {
        return poolInfo.length;
    }

    /**
     * @notice Get user info dengan lock status
     * @param _pid Pool ID
     * @param _user User address
     * @return amount Staked amount
     * @return depositTime Deposit timestamp
     * @return lastClaimTime Last claim timestamp
     * @return canWithdraw Can withdraw status
     * @return canClaim Can claim status
     * @return timeUntilWithdraw Seconds until can withdraw
     * @return timeUntilClaim Seconds until can claim
     */
    function getUserInfoExtended(uint256 _pid, address _user) external view returns (
        uint256 amount,
        uint256 depositTime,
        uint256 lastClaimTime,
        bool canWithdraw,
        bool canClaim,
        uint256 timeUntilWithdraw,
        uint256 timeUntilClaim
    ) {
        UserInfo memory user = userInfo[_pid][_user];
        
        amount = user.amount;
        depositTime = user.depositTime;
        lastClaimTime = user.lastClaimTime;
        
        uint256 withdrawUnlockTime = user.depositTime + MIN_LOCK_PERIOD;
        uint256 claimUnlockTime = user.lastClaimTime + MIN_LOCK_PERIOD;
        
        canWithdraw = block.timestamp >= withdrawUnlockTime && user.amount > 0;
        canClaim = block.timestamp >= claimUnlockTime && user.amount > 0;
        
        timeUntilWithdraw = block.timestamp >= withdrawUnlockTime ? 0 : withdrawUnlockTime - block.timestamp;
        timeUntilClaim = block.timestamp >= claimUnlockTime ? 0 : claimUnlockTime - block.timestamp;
    }

    /**
     * @notice Get multiplier block
     * @param _from From block
     * @param _to To block
     * @return Multiplier
     */
    function getMultiplier(uint256 _from, uint256 _to) public pure returns (uint256) {
        return (_to - _from) * BONUS_MULTIPLIER;
    }

    // ========== INTERNAL FUNCTIONS ==========
    
    /**
     * @notice Update reward variables pool
     * @param _pid Pool ID
     */
    function updatePool(uint256 _pid) public {
        require(_pid < poolInfo.length, "Invalid pool ID");
        
        PoolInfo storage pool = poolInfo[_pid];
        
        if (block.number <= pool.lastRewardBlock) {
            return;
        }
        
        uint256 lpSupply = pool.totalStaked;
        
        if (lpSupply == 0 || totalAllocPoint == 0) {
            pool.lastRewardBlock = block.number;
            return;
        }
        
        uint256 multiplier = getMultiplier(pool.lastRewardBlock, block.number);
        uint256 reward = (multiplier * rewardPerBlock * pool.allocPoint) / totalAllocPoint;
        
        pool.accRewardPerShare += (reward * PRECISION) / lpSupply;
        pool.lastRewardBlock = block.number;
    }

    /**
     * @notice Update semua pool
     * @dev Hati-hati gas limit jika banyak pool!
     */
    function massUpdatePools() public {
        uint256 length = poolInfo.length;
        for (uint256 pid = 0; pid < length; ++pid) {
            updatePool(pid);
        }
    }

    /**
     * @notice Transfer reward dengan safety check
     * @param _to Recipient address
     * @param _amount Amount to transfer
     */
    function safeRewardTransfer(address _to, uint256 _amount) internal {
        uint256 rewardBal = REWARD_TOKEN.balanceOf(address(this));
        if (_amount > rewardBal) {
            REWARD_TOKEN.safeTransfer(_to, rewardBal);
        } else {
            REWARD_TOKEN.safeTransfer(_to, _amount);
        }
    }
}
