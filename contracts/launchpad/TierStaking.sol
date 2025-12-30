// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title TierStaking - Tier System for IDO Launchpad
 * @notice Stake QUICK tokens to get tier level for IDO participation
 * @dev Users stake QUICK to achieve tiers (0-5), higher tier = more allocation
 * @custom:network Monad Mainnet (Chain ID: 143)
 * 
 * ══════════════════════════════════════════════════════════════════
 * TIER SYSTEM (DackieSwap Style):
 * ══════════════════════════════════════════════════════════════════
 * 
 * Tier 0: 0 QUICK         - No access to private sales
 * Tier 1: 100 QUICK       - Basic access, 1x allocation weight
 * Tier 2: 500 QUICK       - 2x allocation weight
 * Tier 3: 2,000 QUICK     - 5x allocation weight
 * Tier 4: 5,000 QUICK     - 10x allocation weight
 * Tier 5: 10,000 QUICK    - 20x allocation weight + guaranteed allocation
 * 
 * Benefits:
 * - Higher tier = larger allocation in private sales
 * - Tier 5 gets guaranteed allocation (no lottery)
 * - Staking rewards in QUICK (optional)
 * 
 * ══════════════════════════════════════════════════════════════════
 */
contract TierStaking is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    // ═══════════════════════════════════════════════════════════════
    // STRUCTS
    // ═══════════════════════════════════════════════════════════════
    
    struct UserInfo {
        uint256 stakedAmount;     // Total QUICK staked
        uint256 tier;             // Current tier (0-5)
        uint256 stakingTime;      // When user started staking
        uint256 lastClaimTime;    // Last reward claim time
        uint256 pendingRewards;   // Accumulated rewards
    }
    
    struct TierInfo {
        uint256 minStake;         // Minimum QUICK required
        uint256 weight;           // Allocation weight multiplier
        bool guaranteed;          // Guaranteed allocation (no lottery)
    }

    // ═══════════════════════════════════════════════════════════════
    // STATE VARIABLES
    // ═══════════════════════════════════════════════════════════════
    
    // QUICK Token on Monad
    IERC20 public quickToken;
    
    // Tier configuration (6 tiers: 0-5)
    TierInfo[6] public tiers;
    
    // User data
    mapping(address => UserInfo) public userInfo;
    address[] public stakers;
    mapping(address => bool) public isStaker;
    
    // Staking stats
    uint256 public totalStaked;
    uint256 public totalStakers;
    
    // Rewards (optional)
    uint256 public rewardRate;        // QUICK per second per staked QUICK (scaled by 1e18)
    uint256 public rewardEndTime;     // When rewards end
    uint256 public lastRewardTime;    // Last reward distribution time
    
    // Lock period
    uint256 public lockPeriod;        // Minimum lock time (default: 7 days)
    
    // Emergency
    bool public emergencyMode;

    // ═══════════════════════════════════════════════════════════════
    // EVENTS
    // ═══════════════════════════════════════════════════════════════
    
    event Staked(address indexed user, uint256 amount, uint256 newTier);
    event Unstaked(address indexed user, uint256 amount, uint256 newTier);
    event TierUpdated(address indexed user, uint256 oldTier, uint256 newTier);
    event RewardsClaimed(address indexed user, uint256 amount);
    event TierConfigUpdated(uint256 tier, uint256 minStake, uint256 weight, bool guaranteed);
    event RewardRateUpdated(uint256 newRate, uint256 endTime);
    event EmergencyModeEnabled();

    // ═══════════════════════════════════════════════════════════════
    // CONSTRUCTOR
    // ═══════════════════════════════════════════════════════════════
    
    /**
     * @notice Deploy TierStaking contract
     * @param _quickToken QUICK token address on Monad
     */
    constructor(address _quickToken) {
        require(_quickToken != address(0), "Invalid QUICK address");
        quickToken = IERC20(_quickToken);
        
        // Initialize default tier configuration
        // Tier 0: No stake required, no weight
        tiers[0] = TierInfo({
            minStake: 0,
            weight: 0,
            guaranteed: false
        });
        
        // Tier 1: 100 QUICK, 1x weight
        tiers[1] = TierInfo({
            minStake: 100 ether,
            weight: 1,
            guaranteed: false
        });
        
        // Tier 2: 500 QUICK, 2x weight
        tiers[2] = TierInfo({
            minStake: 500 ether,
            weight: 2,
            guaranteed: false
        });
        
        // Tier 3: 2,000 QUICK, 5x weight
        tiers[3] = TierInfo({
            minStake: 2000 ether,
            weight: 5,
            guaranteed: false
        });
        
        // Tier 4: 5,000 QUICK, 10x weight
        tiers[4] = TierInfo({
            minStake: 5000 ether,
            weight: 10,
            guaranteed: false
        });
        
        // Tier 5: 10,000 QUICK, 20x weight, guaranteed allocation
        tiers[5] = TierInfo({
            minStake: 10000 ether,
            weight: 20,
            guaranteed: true
        });
        
        // Default lock period: 7 days
        lockPeriod = 7 days;
    }

    // ═══════════════════════════════════════════════════════════════
    // USER FUNCTIONS
    // ═══════════════════════════════════════════════════════════════
    
    /**
     * @notice Stake QUICK tokens to increase tier
     * @param _amount Amount of QUICK to stake
     */
    function stake(uint256 _amount) external nonReentrant {
        require(!emergencyMode, "Emergency mode active");
        require(_amount > 0, "Cannot stake 0");
        
        UserInfo storage user = userInfo[msg.sender];
        
        // Claim pending rewards first
        if (user.stakedAmount > 0) {
            _claimRewards(msg.sender);
        }
        
        // Transfer QUICK from user
        quickToken.safeTransferFrom(msg.sender, address(this), _amount);
        
        // Track new staker
        if (!isStaker[msg.sender]) {
            stakers.push(msg.sender);
            isStaker[msg.sender] = true;
            totalStakers++;
            user.stakingTime = block.timestamp;
        }
        
        uint256 oldTier = user.tier;
        user.stakedAmount += _amount;
        totalStaked += _amount;
        
        // Update tier
        uint256 newTier = _calculateTier(user.stakedAmount);
        if (newTier != oldTier) {
            user.tier = newTier;
            emit TierUpdated(msg.sender, oldTier, newTier);
        }
        
        user.lastClaimTime = block.timestamp;
        
        emit Staked(msg.sender, _amount, newTier);
    }
    
    /**
     * @notice Unstake QUICK tokens
     * @param _amount Amount of QUICK to unstake
     */
    function unstake(uint256 _amount) external nonReentrant {
        UserInfo storage user = userInfo[msg.sender];
        require(user.stakedAmount >= _amount, "Insufficient staked");
        require(_amount > 0, "Cannot unstake 0");
        
        // Check lock period (skip in emergency mode)
        if (!emergencyMode) {
            require(
                block.timestamp >= user.stakingTime + lockPeriod,
                "Still in lock period"
            );
        }
        
        // Claim pending rewards first
        _claimRewards(msg.sender);
        
        uint256 oldTier = user.tier;
        user.stakedAmount -= _amount;
        totalStaked -= _amount;
        
        // Update tier
        uint256 newTier = _calculateTier(user.stakedAmount);
        if (newTier != oldTier) {
            user.tier = newTier;
            emit TierUpdated(msg.sender, oldTier, newTier);
        }
        
        // Transfer QUICK back to user
        quickToken.safeTransfer(msg.sender, _amount);
        
        emit Unstaked(msg.sender, _amount, newTier);
    }
    
    /**
     * @notice Claim staking rewards
     */
    function claimRewards() external nonReentrant {
        _claimRewards(msg.sender);
    }
    
    /**
     * @dev Internal function to claim rewards
     */
    function _claimRewards(address _user) internal {
        UserInfo storage user = userInfo[_user];
        
        uint256 pending = _getPendingRewards(_user);
        if (pending > 0) {
            user.pendingRewards = 0;
            user.lastClaimTime = block.timestamp;
            
            // Check if contract has enough QUICK for rewards
            uint256 balance = quickToken.balanceOf(address(this));
            uint256 available = balance > totalStaked ? balance - totalStaked : 0;
            
            if (pending > available) {
                pending = available;
            }
            
            if (pending > 0) {
                quickToken.safeTransfer(_user, pending);
                emit RewardsClaimed(_user, pending);
            }
        }
    }

    // ═══════════════════════════════════════════════════════════════
    // VIEW FUNCTIONS (Called by IDOPool)
    // ═══════════════════════════════════════════════════════════════
    
    /**
     * @notice Get user's current tier
     * @param _user User address
     * @return User's tier (0-5)
     * @dev This function is called by IDOPool to check tier requirement
     */
    function getUserTier(address _user) external view returns (uint256) {
        return userInfo[_user].tier;
    }
    
    /**
     * @notice Get user's staked amount
     * @param _user User address
     * @return Amount of QUICK staked
     */
    function getStakedAmount(address _user) external view returns (uint256) {
        return userInfo[_user].stakedAmount;
    }
    
    /**
     * @notice Get user's allocation weight
     * @param _user User address
     * @return Allocation weight multiplier
     */
    function getUserWeight(address _user) external view returns (uint256) {
        uint256 tier = userInfo[_user].tier;
        return tiers[tier].weight;
    }
    
    /**
     * @notice Check if user has guaranteed allocation
     * @param _user User address
     * @return True if user has guaranteed allocation
     */
    function hasGuaranteedAllocation(address _user) external view returns (bool) {
        uint256 tier = userInfo[_user].tier;
        return tiers[tier].guaranteed;
    }
    
    /**
     * @notice Get full user info
     * @param _user User address
     */
    function getUserInfo(address _user) external view returns (
        uint256 stakedAmount,
        uint256 tier,
        uint256 weight,
        bool guaranteed,
        uint256 stakingTime,
        uint256 pendingRewards,
        uint256 unlockTime
    ) {
        UserInfo storage user = userInfo[_user];
        TierInfo storage tierInfo = tiers[user.tier];
        
        return (
            user.stakedAmount,
            user.tier,
            tierInfo.weight,
            tierInfo.guaranteed,
            user.stakingTime,
            _getPendingRewards(_user),
            user.stakingTime + lockPeriod
        );
    }
    
    /**
     * @notice Get tier info
     * @param _tier Tier level (0-5)
     */
    function getTierInfo(uint256 _tier) external view returns (
        uint256 minStake,
        uint256 weight,
        bool guaranteed
    ) {
        require(_tier <= 5, "Invalid tier");
        TierInfo storage tier = tiers[_tier];
        return (tier.minStake, tier.weight, tier.guaranteed);
    }
    
    /**
     * @notice Get all tier requirements
     */
    function getAllTiers() external view returns (TierInfo[6] memory) {
        return tiers;
    }
    
    /**
     * @notice Calculate tier for given stake amount
     * @param _amount Stake amount
     * @return Tier level (0-5)
     */
    function calculateTierForAmount(uint256 _amount) external view returns (uint256) {
        return _calculateTier(_amount);
    }
    
    /**
     * @notice Get amount needed to reach next tier
     * @param _user User address
     * @return amountNeeded Amount of QUICK needed
     * @return nextTier Next tier level
     */
    function getAmountToNextTier(address _user) external view returns (
        uint256 amountNeeded,
        uint256 nextTier
    ) {
        UserInfo storage user = userInfo[_user];
        uint256 currentTier = user.tier;
        
        if (currentTier >= 5) {
            return (0, 5); // Already max tier
        }
        
        nextTier = currentTier + 1;
        uint256 required = tiers[nextTier].minStake;
        
        if (user.stakedAmount >= required) {
            amountNeeded = 0;
        } else {
            amountNeeded = required - user.stakedAmount;
        }
    }
    
    /**
     * @notice Get pending rewards for user
     * @param _user User address
     */
    function getPendingRewards(address _user) external view returns (uint256) {
        return _getPendingRewards(_user);
    }
    
    /**
     * @dev Internal: Calculate pending rewards
     */
    function _getPendingRewards(address _user) internal view returns (uint256) {
        UserInfo storage user = userInfo[_user];
        
        if (user.stakedAmount == 0 || rewardRate == 0) {
            return user.pendingRewards;
        }
        
        uint256 endTime = block.timestamp;
        if (rewardEndTime > 0 && endTime > rewardEndTime) {
            endTime = rewardEndTime;
        }
        
        if (endTime <= user.lastClaimTime) {
            return user.pendingRewards;
        }
        
        uint256 duration = endTime - user.lastClaimTime;
        uint256 rewards = (user.stakedAmount * rewardRate * duration) / 1e18;
        
        return user.pendingRewards + rewards;
    }
    
    /**
     * @dev Internal: Calculate tier based on staked amount
     */
    function _calculateTier(uint256 _amount) internal view returns (uint256) {
        for (uint256 i = 5; i >= 1; i--) {
            if (_amount >= tiers[i].minStake) {
                return i;
            }
        }
        return 0;
    }
    
    /**
     * @notice Get total stakers count
     */
    function getTotalStakers() external view returns (uint256) {
        return totalStakers;
    }
    
    /**
     * @notice Get stakers by tier
     * @param _tier Tier level
     */
    function getStakersByTier(uint256 _tier) external view returns (uint256 count) {
        for (uint256 i = 0; i < stakers.length; i++) {
            if (userInfo[stakers[i]].tier == _tier) {
                count++;
            }
        }
    }

    // ═══════════════════════════════════════════════════════════════
    // ADMIN FUNCTIONS
    // ═══════════════════════════════════════════════════════════════
    
    /**
     * @notice Update tier configuration
     * @param _tier Tier level (1-5, tier 0 is always 0)
     * @param _minStake Minimum stake required
     * @param _weight Allocation weight
     * @param _guaranteed Whether tier has guaranteed allocation
     */
    function setTierConfig(
        uint256 _tier,
        uint256 _minStake,
        uint256 _weight,
        bool _guaranteed
    ) external onlyOwner {
        require(_tier >= 1 && _tier <= 5, "Invalid tier");
        require(_minStake > 0, "Min stake must be > 0");
        
        // Ensure tiers are in ascending order
        if (_tier > 1) {
            require(_minStake > tiers[_tier - 1].minStake, "Must be > lower tier");
        }
        if (_tier < 5) {
            require(_minStake < tiers[_tier + 1].minStake || tiers[_tier + 1].minStake == 0, "Must be < higher tier");
        }
        
        tiers[_tier] = TierInfo({
            minStake: _minStake,
            weight: _weight,
            guaranteed: _guaranteed
        });
        
        emit TierConfigUpdated(_tier, _minStake, _weight, _guaranteed);
    }
    
    /**
     * @notice Set reward rate
     * @param _rewardRate Rewards per second per staked QUICK (scaled by 1e18)
     * @param _duration Duration in seconds
     */
    function setRewardRate(uint256 _rewardRate, uint256 _duration) external onlyOwner {
        rewardRate = _rewardRate;
        rewardEndTime = block.timestamp + _duration;
        lastRewardTime = block.timestamp;
        
        emit RewardRateUpdated(_rewardRate, rewardEndTime);
    }
    
    /**
     * @notice Set lock period
     * @param _lockPeriod New lock period in seconds
     */
    function setLockPeriod(uint256 _lockPeriod) external onlyOwner {
        require(_lockPeriod <= 30 days, "Max 30 days");
        lockPeriod = _lockPeriod;
    }
    
    /**
     * @notice Deposit reward tokens
     * @param _amount Amount of QUICK to deposit as rewards
     */
    function depositRewards(uint256 _amount) external onlyOwner {
        require(_amount > 0, "Cannot deposit 0");
        quickToken.safeTransferFrom(msg.sender, address(this), _amount);
    }
    
    /**
     * @notice Enable emergency mode (allows unstaking without lock)
     */
    function enableEmergencyMode() external onlyOwner {
        emergencyMode = true;
        emit EmergencyModeEnabled();
    }
    
    /**
     * @notice Emergency withdraw stuck tokens (not staked QUICK)
     * @param _token Token address
     * @param _amount Amount to withdraw
     */
    function emergencyWithdrawToken(address _token, uint256 _amount) external onlyOwner {
        if (_token == address(quickToken)) {
            // Can only withdraw excess QUICK (rewards)
            uint256 balance = quickToken.balanceOf(address(this));
            uint256 excess = balance > totalStaked ? balance - totalStaked : 0;
            require(_amount <= excess, "Cannot withdraw staked");
        }
        IERC20(_token).safeTransfer(owner(), _amount);
    }
}
