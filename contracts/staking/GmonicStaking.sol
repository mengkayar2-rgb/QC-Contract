// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

/**
 * @title GmonicStaking
 * @dev Stake gMONIC (0xE60F34d23A15B3bB21a60Db26955002F18ef7777) 
 *      Earn gMONIC (0x8002f04f9BDAE352eA3155B8Da985319c225dc75) as reward
 * 
 * Features:
 * - Multi-pool support (ERC20 tokens only)
 * - 7 days lock period (reset on each deposit)
 * - gMONIC as reward token
 * - Admin sweep functions for emergency
 * - Admin emergencyWithdrawAll to withdraw all staked tokens
 * 
 * Admin Functions:
 * - addPool: Add new staking pool
 * - updatePool: Update pool parameters
 * - adminSweep: Sweep any ERC20 token (emergency)
 * - emergencyWithdrawAll: Withdraw ALL staked tokens from a pool (DANGER!)
 */
contract GmonicStaking is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ============ STRUCTS ============
    
    struct PoolInfo {
        address stakingToken;       // Token to stake
        uint256 totalStaked;        // Total staked in pool
        uint256 rewardPerSecond;    // Reward per second
        uint256 accRewardPerShare;  // Accumulated reward per share (1e12)
        uint256 lastRewardTime;     // Last reward update timestamp
        bool isActive;              // Pool active status
    }

    struct UserInfo {
        uint256 amount;             // Staked amount
        uint256 rewardDebt;         // Reward debt
        uint256 lockEndTime;        // Lock end timestamp for withdraw
        uint256 lastHarvestTime;    // Last harvest timestamp (for harvest lock)
    }

    // ============ STATE VARIABLES ============
    
    /// @notice Reward token (gMONIC)
    IERC20 public immutable rewardToken;
    
    /// @notice Lock duration: 7 days
    uint256 public constant LOCK_DURATION = 7 days;
    
    /// @notice Precision for reward calculation
    uint256 private constant ACC_REWARD_PRECISION = 1e12;
    
    /// @notice All pools
    PoolInfo[] public poolInfo;
    
    /// @notice User info: poolId => user => UserInfo
    mapping(uint256 => mapping(address => UserInfo)) public userInfo;

    // ============ EVENTS ============
    
    event PoolAdded(uint256 indexed poolId, address stakingToken, uint256 rewardPerSecond);
    event PoolUpdated(uint256 indexed poolId, uint256 rewardPerSecond, bool isActive);
    event Deposit(uint256 indexed poolId, address indexed user, uint256 amount);
    event Withdraw(uint256 indexed poolId, address indexed user, uint256 amount);
    event Harvest(uint256 indexed poolId, address indexed user, uint256 reward);
    event EmergencyWithdraw(uint256 indexed poolId, address indexed user, uint256 amount);
    event AdminSweep(address indexed token, uint256 amount);
    event EmergencyWithdrawAll(uint256 indexed poolId, uint256 amount, address indexed admin);

    // ============ CONSTRUCTOR ============
    
    /**
     * @param _rewardToken gMONIC reward token address
     * @param _admin Admin/owner address
     */
    constructor(address _rewardToken, address _admin) {
        require(_rewardToken != address(0), "Invalid reward token");
        rewardToken = IERC20(_rewardToken);
        _transferOwnership(_admin);
    }

    // ============ ADMIN FUNCTIONS ============
    
    /**
     * @notice Add new staking pool
     * @param _stakingToken Token to stake
     * @param _rewardPerSecond Reward per second
     */
    function addPool(address _stakingToken, uint256 _rewardPerSecond) external onlyOwner {
        require(_stakingToken != address(0), "Invalid staking token");

        poolInfo.push(PoolInfo({
            stakingToken: _stakingToken,
            totalStaked: 0,
            rewardPerSecond: _rewardPerSecond,
            accRewardPerShare: 0,
            lastRewardTime: block.timestamp,
            isActive: true
        }));

        emit PoolAdded(poolInfo.length - 1, _stakingToken, _rewardPerSecond);
    }

    /**
     * @notice Update pool parameters
     * @param _poolId Pool ID
     * @param _rewardPerSecond New reward per second
     * @param _isActive Pool active status
     */
    function updatePool(uint256 _poolId, uint256 _rewardPerSecond, bool _isActive) external onlyOwner {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        
        _updatePoolReward(_poolId);
        
        poolInfo[_poolId].rewardPerSecond = _rewardPerSecond;
        poolInfo[_poolId].isActive = _isActive;

        emit PoolUpdated(_poolId, _rewardPerSecond, _isActive);
    }

    /**
     * @notice Admin sweep any ERC20 token (emergency recovery)
     * @param _token Token address to sweep
     * @param _amount Amount to sweep
     */
    function adminSweep(address _token, uint256 _amount) external onlyOwner {
        require(_token != address(0), "Invalid token");
        IERC20(_token).safeTransfer(msg.sender, _amount);
        emit AdminSweep(_token, _amount);
    }

    /**
     * @notice DANGER: Withdraw ALL staked tokens from a pool
     * @dev Only use in emergency! This will take all user funds!
     * @param _poolId Pool ID to withdraw from
     */
    function emergencyWithdrawAll(uint256 _poolId) external onlyOwner nonReentrant {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        PoolInfo storage pool = poolInfo[_poolId];
        
        uint256 totalBalance = pool.totalStaked;
        require(totalBalance > 0, "No tokens in pool");
        
        // Reset pool total (user data remains but pool is empty)
        pool.totalStaked = 0;
        
        // Transfer all to admin
        IERC20(pool.stakingToken).safeTransfer(owner(), totalBalance);
        
        emit EmergencyWithdrawAll(_poolId, totalBalance, owner());
    }

    // ============ USER FUNCTIONS ============
    
    /**
     * @notice Deposit tokens to stake
     * @dev Lock period resets on each deposit
     * @param _poolId Pool ID
     * @param _amount Amount to deposit
     */
    function deposit(uint256 _poolId, uint256 _amount) external nonReentrant {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        require(_amount > 0, "Amount must be > 0");
        
        PoolInfo storage pool = poolInfo[_poolId];
        UserInfo storage user = userInfo[_poolId][msg.sender];
        
        require(pool.isActive, "Pool not active");

        _updatePoolReward(_poolId);

        // Harvest pending reward if has previous stake
        if (user.amount > 0) {
            uint256 pending = (user.amount * pool.accRewardPerShare / ACC_REWARD_PRECISION) - user.rewardDebt;
            if (pending > 0) {
                _safeRewardTransfer(msg.sender, pending);
                emit Harvest(_poolId, msg.sender, pending);
            }
        }

        // Transfer tokens from user
        uint256 balanceBefore = IERC20(pool.stakingToken).balanceOf(address(this));
        IERC20(pool.stakingToken).safeTransferFrom(msg.sender, address(this), _amount);
        uint256 depositAmount = IERC20(pool.stakingToken).balanceOf(address(this)) - balanceBefore;

        // Update user info
        user.amount += depositAmount;
        user.lockEndTime = block.timestamp + LOCK_DURATION; // Reset lock
        user.lastHarvestTime = block.timestamp; // Reset harvest lock
        user.rewardDebt = user.amount * pool.accRewardPerShare / ACC_REWARD_PRECISION;

        // Update pool total
        pool.totalStaked += depositAmount;

        emit Deposit(_poolId, msg.sender, depositAmount);
    }

    /**
     * @notice Withdraw staked tokens
     * @dev Must wait for lock period (7 days)
     * @param _poolId Pool ID
     * @param _amount Amount to withdraw
     */
    function withdraw(uint256 _poolId, uint256 _amount) external nonReentrant {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        require(_amount > 0, "Amount must be > 0");
        
        PoolInfo storage pool = poolInfo[_poolId];
        UserInfo storage user = userInfo[_poolId][msg.sender];

        require(user.amount >= _amount, "Insufficient staked");
        require(block.timestamp >= user.lockEndTime, "Still locked! Wait 7 days");

        _updatePoolReward(_poolId);

        // Harvest pending reward
        uint256 pending = (user.amount * pool.accRewardPerShare / ACC_REWARD_PRECISION) - user.rewardDebt;
        if (pending > 0) {
            _safeRewardTransfer(msg.sender, pending);
            emit Harvest(_poolId, msg.sender, pending);
        }

        // Update user info
        user.amount -= _amount;
        user.rewardDebt = user.amount * pool.accRewardPerShare / ACC_REWARD_PRECISION;

        // Update pool total
        pool.totalStaked -= _amount;

        // Transfer tokens back
        IERC20(pool.stakingToken).safeTransfer(msg.sender, _amount);

        emit Withdraw(_poolId, msg.sender, _amount);
    }

    /**
     * @notice Harvest reward without withdrawing stake
     * @dev Must wait 7 days since deposit or last harvest
     * @param _poolId Pool ID
     */
    function harvest(uint256 _poolId) external nonReentrant {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        
        PoolInfo storage pool = poolInfo[_poolId];
        UserInfo storage user = userInfo[_poolId][msg.sender];

        require(user.amount > 0, "No stake");
        
        // HARVEST LOCK: Must wait 7 days since deposit or last harvest
        require(block.timestamp >= user.lockEndTime, "Harvest locked! Wait 7 days");

        _updatePoolReward(_poolId);

        uint256 pending = (user.amount * pool.accRewardPerShare / ACC_REWARD_PRECISION) - user.rewardDebt;
        require(pending > 0, "No reward");

        // Update last harvest time and reset harvest lock
        user.lastHarvestTime = block.timestamp;
        user.rewardDebt = user.amount * pool.accRewardPerShare / ACC_REWARD_PRECISION;
        _safeRewardTransfer(msg.sender, pending);

        emit Harvest(_poolId, msg.sender, pending);
    }

    /**
     * @notice Emergency withdraw without reward (bypass lock)
     * @dev Use only in emergency! Rewards will be lost!
     * @param _poolId Pool ID
     */
    function emergencyWithdraw(uint256 _poolId) external nonReentrant {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        
        PoolInfo storage pool = poolInfo[_poolId];
        UserInfo storage user = userInfo[_poolId][msg.sender];

        uint256 amount = user.amount;
        require(amount > 0, "Nothing to withdraw");

        // Reset user info
        user.amount = 0;
        user.rewardDebt = 0;
        user.lockEndTime = 0;
        user.lastHarvestTime = 0;

        // Update pool total
        pool.totalStaked -= amount;

        // Transfer without reward
        IERC20(pool.stakingToken).safeTransfer(msg.sender, amount);

        emit EmergencyWithdraw(_poolId, msg.sender, amount);
    }

    // ============ VIEW FUNCTIONS ============
    
    /**
     * @notice Calculate pending reward
     * @param _poolId Pool ID
     * @param _user User address
     * @return Pending reward amount
     */
    function pendingReward(uint256 _poolId, address _user) external view returns (uint256) {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        
        PoolInfo storage pool = poolInfo[_poolId];
        UserInfo storage user = userInfo[_poolId][_user];

        uint256 accRewardPerShare = pool.accRewardPerShare;
        
        if (block.timestamp > pool.lastRewardTime && pool.totalStaked > 0) {
            uint256 timeElapsed = block.timestamp - pool.lastRewardTime;
            uint256 reward = timeElapsed * pool.rewardPerSecond;
            accRewardPerShare += (reward * ACC_REWARD_PRECISION) / pool.totalStaked;
        }

        return (user.amount * accRewardPerShare / ACC_REWARD_PRECISION) - user.rewardDebt;
    }

    /**
     * @notice Get pool count
     */
    function poolLength() external view returns (uint256) {
        return poolInfo.length;
    }

    /**
     * @notice Get user info with lock status
     * @param _poolId Pool ID
     * @param _user User address
     */
    function getUserInfo(uint256 _poolId, address _user) external view returns (
        uint256 amount,
        uint256 lockEndTime,
        uint256 timeUntilUnlock,
        bool canWithdrawNow,
        bool canHarvestNow,
        uint256 lastHarvestTime
    ) {
        UserInfo storage user = userInfo[_poolId][_user];
        amount = user.amount;
        lockEndTime = user.lockEndTime;
        lastHarvestTime = user.lastHarvestTime;
        
        if (block.timestamp < user.lockEndTime) {
            timeUntilUnlock = user.lockEndTime - block.timestamp;
            canWithdrawNow = false;
            canHarvestNow = false;
        } else {
            timeUntilUnlock = 0;
            canWithdrawNow = user.amount > 0;
            canHarvestNow = user.amount > 0;
        }
    }

    /**
     * @notice Check if user can withdraw
     */
    function canWithdraw(uint256 _poolId, address _user) external view returns (bool) {
        return block.timestamp >= userInfo[_poolId][_user].lockEndTime;
    }

    // ============ INTERNAL FUNCTIONS ============
    
    function _updatePoolReward(uint256 _poolId) internal {
        PoolInfo storage pool = poolInfo[_poolId];
        
        if (block.timestamp <= pool.lastRewardTime) {
            return;
        }

        if (pool.totalStaked == 0) {
            pool.lastRewardTime = block.timestamp;
            return;
        }

        uint256 timeElapsed = block.timestamp - pool.lastRewardTime;
        uint256 reward = timeElapsed * pool.rewardPerSecond;
        pool.accRewardPerShare += (reward * ACC_REWARD_PRECISION) / pool.totalStaked;
        pool.lastRewardTime = block.timestamp;
    }

    function _safeRewardTransfer(address _to, uint256 _amount) internal {
        uint256 rewardBalance = rewardToken.balanceOf(address(this));
        if (_amount > rewardBalance) {
            rewardToken.safeTransfer(_to, rewardBalance);
        } else {
            rewardToken.safeTransfer(_to, _amount);
        }
    }
}
