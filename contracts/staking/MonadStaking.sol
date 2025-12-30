// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

/**
 * @title MonadStaking
 * @dev Multi-pool staking contract untuk MON (native) dan ERC20 tokens
 * @notice User stake MON/MONIC dan earn wMON sebagai reward
 * 
 * Features:
 * - Multi-pool support (Native MON + ERC20 tokens)
 * - 7 hari lock period (reset setiap deposit)
 * - wMON sebagai reward token
 * - Admin sweep functions untuk emergency
 */
contract MonadStaking is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ============ STRUCTS ============
    
    /**
     * @dev Informasi setiap pool staking
     * @param stakingToken Address token yang di-stake (address(0) untuk native MON)
     * @param totalStaked Total amount yang di-stake di pool ini
     * @param rewardPerSecond Reward wMON per detik untuk pool ini
     * @param accRewardPerShare Accumulated reward per share (scaled by 1e12)
     * @param lastRewardTime Timestamp terakhir reward di-update
     * @param isNative True jika pool untuk native coin (MON)
     * @param isActive Status aktif pool
     */
    struct PoolInfo {
        address stakingToken;
        uint256 totalStaked;
        uint256 rewardPerSecond;
        uint256 accRewardPerShare;
        uint256 lastRewardTime;
        bool isNative;
        bool isActive;
    }

    /**
     * @dev Informasi staking user per pool
     * @param amount Jumlah yang di-stake
     * @param rewardDebt Reward debt untuk kalkulasi pending reward
     * @param lockEndTime Waktu unlock (7 hari setelah deposit terakhir)
     */
    struct UserInfo {
        uint256 amount;
        uint256 rewardDebt;
        uint256 lockEndTime;
    }

    // ============ STATE VARIABLES ============
    
    /// @notice Token reward (wMON)
    IERC20 public immutable rewardToken;
    
    /// @notice Lock duration dalam detik (7 hari)
    uint256 public constant LOCK_DURATION = 7 days;
    
    /// @notice Precision untuk kalkulasi reward
    uint256 private constant ACC_REWARD_PRECISION = 1e12;
    
    /// @notice Array semua pool
    PoolInfo[] public poolInfo;
    
    /// @notice Mapping: poolId => user address => UserInfo
    mapping(uint256 => mapping(address => UserInfo)) public userInfo;

    // ============ EVENTS ============
    
    event PoolAdded(uint256 indexed poolId, address stakingToken, uint256 rewardPerSecond, bool isNative);
    event Deposit(uint256 indexed poolId, address indexed user, uint256 amount);
    event Withdraw(uint256 indexed poolId, address indexed user, uint256 amount);
    event Harvest(uint256 indexed poolId, address indexed user, uint256 reward);
    event EmergencyWithdraw(uint256 indexed poolId, address indexed user, uint256 amount);
    event AdminSweep(address indexed token, uint256 amount);
    event AdminSweepNative(uint256 amount);
    event PoolUpdated(uint256 indexed poolId, uint256 rewardPerSecond, bool isActive);

    // ============ CONSTRUCTOR ============
    
    /**
     * @dev Constructor
     * @param _rewardToken Address wMON token sebagai reward
     * @param _admin Address admin/owner contract
     */
    constructor(address _rewardToken, address _admin) {
        require(_rewardToken != address(0), "Invalid reward token");
        rewardToken = IERC20(_rewardToken);
        _transferOwnership(_admin);
    }

    // ============ ADMIN FUNCTIONS ============
    
    /**
     * @notice Menambah pool staking baru
     * @dev Hanya owner yang bisa memanggil
     * @param _stakingToken Address token untuk di-stake (address(0) untuk native MON)
     * @param _rewardPerSecond Reward per detik untuk pool ini
     * @param _isNative True jika pool untuk native coin
     */
    function addPool(
        address _stakingToken,
        uint256 _rewardPerSecond,
        bool _isNative
    ) external onlyOwner {
        // Validasi: jika native, stakingToken harus address(0)
        if (_isNative) {
            require(_stakingToken == address(0), "Native pool must have zero address");
        } else {
            require(_stakingToken != address(0), "ERC20 pool needs valid token");
        }

        poolInfo.push(PoolInfo({
            stakingToken: _stakingToken,
            totalStaked: 0,
            rewardPerSecond: _rewardPerSecond,
            accRewardPerShare: 0,
            lastRewardTime: block.timestamp,
            isNative: _isNative,
            isActive: true
        }));

        emit PoolAdded(poolInfo.length - 1, _stakingToken, _rewardPerSecond, _isNative);
    }

    /**
     * @notice Update parameter pool
     * @param _poolId ID pool yang akan di-update
     * @param _rewardPerSecond Reward per second baru
     * @param _isActive Status aktif pool
     */
    function updatePool(uint256 _poolId, uint256 _rewardPerSecond, bool _isActive) external onlyOwner {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        
        // Update reward terlebih dahulu
        _updatePoolReward(_poolId);
        
        poolInfo[_poolId].rewardPerSecond = _rewardPerSecond;
        poolInfo[_poolId].isActive = _isActive;

        emit PoolUpdated(_poolId, _rewardPerSecond, _isActive);
    }

    /**
     * @notice Admin sweep ERC20 token dari contract (emergency)
     * @dev Hanya owner, untuk emergency recovery
     * @param _token Address token yang akan di-sweep
     * @param _amount Jumlah yang akan di-sweep
     */
    function adminSweep(address _token, uint256 _amount) external onlyOwner {
        require(_token != address(0), "Invalid token address");
        IERC20(_token).safeTransfer(msg.sender, _amount);
        emit AdminSweep(_token, _amount);
    }

    /**
     * @notice Admin sweep native coin dari contract (emergency)
     * @dev Hanya owner, untuk emergency recovery
     * @param _amount Jumlah native coin yang akan di-sweep
     */
    function adminSweepNative(uint256 _amount) external onlyOwner {
        require(address(this).balance >= _amount, "Insufficient native balance");
        (bool success, ) = msg.sender.call{value: _amount}("");
        require(success, "Native transfer failed");
        emit AdminSweepNative(_amount);
    }

    // ============ USER FUNCTIONS ============
    
    /**
     * @notice Deposit token ke pool untuk staking
     * @dev Lock period 7 hari, reset setiap deposit baru
     * @param _poolId ID pool untuk deposit
     * @param _amount Jumlah yang akan di-deposit (ignored untuk native pool)
     */
    function deposit(uint256 _poolId, uint256 _amount) external payable nonReentrant {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        PoolInfo storage pool = poolInfo[_poolId];
        UserInfo storage user = userInfo[_poolId][msg.sender];
        
        require(pool.isActive, "Pool not active");

        // Update pool reward
        _updatePoolReward(_poolId);

        // Harvest pending reward jika ada stake sebelumnya
        if (user.amount > 0) {
            uint256 pending = (user.amount * pool.accRewardPerShare / ACC_REWARD_PRECISION) - user.rewardDebt;
            if (pending > 0) {
                _safeRewardTransfer(msg.sender, pending);
                emit Harvest(_poolId, msg.sender, pending);
            }
        }

        // Handle deposit berdasarkan tipe pool
        uint256 depositAmount;
        if (pool.isNative) {
            // Native MON deposit
            require(msg.value > 0, "Must send MON");
            depositAmount = msg.value;
        } else {
            // ERC20 token deposit
            require(_amount > 0, "Amount must be > 0");
            require(msg.value == 0, "Don't send MON to ERC20 pool");
            
            uint256 balanceBefore = IERC20(pool.stakingToken).balanceOf(address(this));
            IERC20(pool.stakingToken).safeTransferFrom(msg.sender, address(this), _amount);
            depositAmount = IERC20(pool.stakingToken).balanceOf(address(this)) - balanceBefore;
        }

        // Update user info
        user.amount += depositAmount;
        user.lockEndTime = block.timestamp + LOCK_DURATION; // Reset lock timer
        user.rewardDebt = user.amount * pool.accRewardPerShare / ACC_REWARD_PRECISION;

        // Update pool total
        pool.totalStaked += depositAmount;

        emit Deposit(_poolId, msg.sender, depositAmount);
    }

    /**
     * @notice Withdraw staked token dari pool
     * @dev Harus melewati lock period 7 hari
     * @param _poolId ID pool untuk withdraw
     * @param _amount Jumlah yang akan di-withdraw
     */
    function withdraw(uint256 _poolId, uint256 _amount) external nonReentrant {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        PoolInfo storage pool = poolInfo[_poolId];
        UserInfo storage user = userInfo[_poolId][msg.sender];

        require(user.amount >= _amount, "Insufficient staked amount");
        require(_amount > 0, "Amount must be > 0");
        
        // VALIDASI LOCK PERIOD - User harus menunggu 7 hari setelah deposit terakhir
        require(block.timestamp >= user.lockEndTime, "Still locked! Wait until lock period ends");

        // Update pool reward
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

        // Transfer token kembali ke user
        if (pool.isNative) {
            (bool success, ) = msg.sender.call{value: _amount}("");
            require(success, "Native transfer failed");
        } else {
            IERC20(pool.stakingToken).safeTransfer(msg.sender, _amount);
        }

        emit Withdraw(_poolId, msg.sender, _amount);
    }

    /**
     * @notice Harvest reward tanpa withdraw stake
     * @param _poolId ID pool untuk harvest
     */
    function harvest(uint256 _poolId) external nonReentrant {
        require(_poolId < poolInfo.length, "Invalid pool ID");
        PoolInfo storage pool = poolInfo[_poolId];
        UserInfo storage user = userInfo[_poolId][msg.sender];

        _updatePoolReward(_poolId);

        uint256 pending = (user.amount * pool.accRewardPerShare / ACC_REWARD_PRECISION) - user.rewardDebt;
        require(pending > 0, "No reward to harvest");

        user.rewardDebt = user.amount * pool.accRewardPerShare / ACC_REWARD_PRECISION;
        _safeRewardTransfer(msg.sender, pending);

        emit Harvest(_poolId, msg.sender, pending);
    }

    /**
     * @notice Emergency withdraw tanpa reward (bypass lock)
     * @dev Gunakan hanya dalam keadaan darurat, reward akan hilang
     * @param _poolId ID pool untuk emergency withdraw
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

        // Update pool total
        pool.totalStaked -= amount;

        // Transfer tanpa reward
        if (pool.isNative) {
            (bool success, ) = msg.sender.call{value: amount}("");
            require(success, "Native transfer failed");
        } else {
            IERC20(pool.stakingToken).safeTransfer(msg.sender, amount);
        }

        emit EmergencyWithdraw(_poolId, msg.sender, amount);
    }

    // ============ VIEW FUNCTIONS ============
    
    /**
     * @notice Hitung pending reward user untuk frontend
     * @dev Realtime calculation termasuk reward yang belum di-update
     * @param _poolId ID pool
     * @param _user Address user
     * @return Pending reward dalam wMON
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
     * @notice Get jumlah pool yang ada
     * @return Jumlah pool
     */
    function poolLength() external view returns (uint256) {
        return poolInfo.length;
    }

    /**
     * @notice Get info lengkap user di pool tertentu
     * @param _poolId ID pool
     * @param _user Address user
     * @return amount Jumlah staked
     * @return lockEndTime Waktu unlock
     * @return timeUntilUnlock Detik sampai unlock (0 jika sudah unlock)
     */
    function getUserInfo(uint256 _poolId, address _user) external view returns (
        uint256 amount,
        uint256 lockEndTime,
        uint256 timeUntilUnlock
    ) {
        UserInfo storage user = userInfo[_poolId][_user];
        amount = user.amount;
        lockEndTime = user.lockEndTime;
        
        if (block.timestamp < user.lockEndTime) {
            timeUntilUnlock = user.lockEndTime - block.timestamp;
        } else {
            timeUntilUnlock = 0;
        }
    }

    /**
     * @notice Check apakah user bisa withdraw
     * @param _poolId ID pool
     * @param _user Address user
     * @return True jika sudah bisa withdraw
     */
    function canWithdraw(uint256 _poolId, address _user) external view returns (bool) {
        return block.timestamp >= userInfo[_poolId][_user].lockEndTime;
    }

    // ============ INTERNAL FUNCTIONS ============
    
    /**
     * @dev Update accumulated reward per share untuk pool
     * @param _poolId ID pool yang akan di-update
     */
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

    /**
     * @dev Safe transfer reward, handle jika balance tidak cukup
     * @param _to Address penerima
     * @param _amount Jumlah reward
     */
    function _safeRewardTransfer(address _to, uint256 _amount) internal {
        uint256 rewardBalance = rewardToken.balanceOf(address(this));
        if (_amount > rewardBalance) {
            rewardToken.safeTransfer(_to, rewardBalance);
        } else {
            rewardToken.safeTransfer(_to, _amount);
        }
    }

    // ============ RECEIVE FUNCTION ============
    
    /// @notice Receive native MON
    receive() external payable {}
}
