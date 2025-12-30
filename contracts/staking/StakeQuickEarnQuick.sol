// SPDX-License-Identifier: MIT
pragma solidity =0.6.6;

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
}

/**
 * @title StakeQuickEarnQuick
 * @dev Stake QUICK tokens to earn QUICK rewards with auto-compound feature
 * Features:
 * - Lock period with early withdrawal penalty
 * - Auto-compound with bonus
 * - Min/Max stake limits
 * - Reward rate per block
 */
contract StakeQuickEarnQuick {
    IERC20 public quickToken;
    address public owner;
    
    // Staking parameters
    uint256 public rewardRate;           // QUICK per block (in wei)
    uint256 public minStake = 1e18;      // 1 QUICK minimum
    uint256 public maxStake = 1000e18;   // 1000 QUICK maximum per user
    uint256 public lockPeriod = 365 days; // Default lock period
    uint256 public earlyWithdrawPenalty = 10; // 10% penalty
    uint256 public compoundBonus = 1;    // 1% bonus on compound
    
    // User stake info
    struct StakeInfo {
        uint256 amount;          // Staked amount
        uint256 rewardDebt;      // Reward debt for calculation
        uint256 lockEndTime;     // When lock period ends
        uint256 lastStakeBlock;  // Last block when staked/compounded
    }
    
    mapping(address => StakeInfo) public stakes;
    
    // Pool info
    uint256 public totalStaked;
    uint256 public accRewardPerShare;
    uint256 public lastRewardBlock;
    
    // Events
    event Staked(address indexed user, uint256 amount, uint256 lockEndTime);
    event Unstaked(address indexed user, uint256 amount, uint256 penalty);
    event RewardClaimed(address indexed user, uint256 amount);
    event Compounded(address indexed user, uint256 reward, uint256 bonus);
    event RewardRateUpdated(uint256 newRate);
    event ParametersUpdated(uint256 minStake, uint256 maxStake, uint256 lockPeriod);
    
    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }
    
    constructor(
        address _quickToken,
        uint256 _rewardRate
    ) public {
        quickToken = IERC20(_quickToken);
        rewardRate = _rewardRate;
        owner = msg.sender;
        lastRewardBlock = block.number;
    }
    
    // Update pool rewards
    function updatePool() public {
        if (block.number <= lastRewardBlock) {
            return;
        }
        
        if (totalStaked == 0) {
            lastRewardBlock = block.number;
            return;
        }
        
        uint256 blocks = block.number - lastRewardBlock;
        uint256 reward = blocks * rewardRate;
        accRewardPerShare += (reward * 1e12) / totalStaked;
        lastRewardBlock = block.number;
    }
    
    // Calculate pending rewards for a user
    function pendingReward(address _user) public view returns (uint256) {
        StakeInfo storage user = stakes[_user];
        if (user.amount == 0) {
            return 0;
        }
        
        uint256 _accRewardPerShare = accRewardPerShare;
        if (block.number > lastRewardBlock && totalStaked > 0) {
            uint256 blocks = block.number - lastRewardBlock;
            uint256 reward = blocks * rewardRate;
            _accRewardPerShare += (reward * 1e12) / totalStaked;
        }
        
        return (user.amount * _accRewardPerShare / 1e12) - user.rewardDebt;
    }
    
    // Stake QUICK tokens
    function stake(uint256 _amount) external {
        require(_amount >= minStake, "Below minimum stake");
        
        StakeInfo storage user = stakes[msg.sender];
        require(user.amount + _amount <= maxStake, "Exceeds maximum stake");
        
        updatePool();
        
        // Claim pending rewards first if any
        if (user.amount > 0) {
            uint256 pending = (user.amount * accRewardPerShare / 1e12) - user.rewardDebt;
            if (pending > 0) {
                safeQuickTransfer(msg.sender, pending);
                emit RewardClaimed(msg.sender, pending);
            }
        }
        
        // Transfer QUICK from user
        require(quickToken.transferFrom(msg.sender, address(this), _amount), "Transfer failed");
        
        // Update user stake
        user.amount += _amount;
        user.rewardDebt = user.amount * accRewardPerShare / 1e12;
        user.lockEndTime = block.timestamp + lockPeriod;
        user.lastStakeBlock = block.number;
        
        totalStaked += _amount;
        
        emit Staked(msg.sender, _amount, user.lockEndTime);
    }
    
    // Unstake QUICK tokens
    function unstake(uint256 _amount) external {
        StakeInfo storage user = stakes[msg.sender];
        require(user.amount >= _amount, "Insufficient staked amount");
        
        updatePool();
        
        // Calculate pending rewards
        uint256 pending = (user.amount * accRewardPerShare / 1e12) - user.rewardDebt;
        
        // Calculate penalty if early withdrawal
        uint256 penalty = 0;
        uint256 withdrawAmount = _amount;
        
        if (block.timestamp < user.lockEndTime) {
            penalty = (_amount * earlyWithdrawPenalty) / 100;
            withdrawAmount = _amount - penalty;
        }
        
        // Update user stake
        user.amount -= _amount;
        user.rewardDebt = user.amount * accRewardPerShare / 1e12;
        
        totalStaked -= _amount;
        
        // Transfer tokens
        if (pending > 0) {
            safeQuickTransfer(msg.sender, pending);
            emit RewardClaimed(msg.sender, pending);
        }
        
        require(quickToken.transfer(msg.sender, withdrawAmount), "Transfer failed");
        
        // Penalty goes to contract (can be used for rewards)
        emit Unstaked(msg.sender, withdrawAmount, penalty);
    }
    
    // Claim rewards without unstaking
    function claim() external {
        StakeInfo storage user = stakes[msg.sender];
        require(user.amount > 0, "No stake");
        
        updatePool();
        
        uint256 pending = (user.amount * accRewardPerShare / 1e12) - user.rewardDebt;
        require(pending > 0, "No rewards");
        
        user.rewardDebt = user.amount * accRewardPerShare / 1e12;
        
        safeQuickTransfer(msg.sender, pending);
        
        emit RewardClaimed(msg.sender, pending);
    }
    
    // Compound rewards (restake rewards with bonus)
    function compound() external {
        StakeInfo storage user = stakes[msg.sender];
        require(user.amount > 0, "No stake");
        
        updatePool();
        
        uint256 pending = (user.amount * accRewardPerShare / 1e12) - user.rewardDebt;
        require(pending > 0, "No rewards to compound");
        
        // Calculate bonus
        uint256 bonus = (pending * compoundBonus) / 100;
        uint256 totalCompound = pending + bonus;
        
        // Check max stake limit
        require(user.amount + totalCompound <= maxStake, "Compound exceeds max stake");
        
        // Add to stake
        user.amount += totalCompound;
        user.rewardDebt = user.amount * accRewardPerShare / 1e12;
        user.lastStakeBlock = block.number;
        
        totalStaked += totalCompound;
        
        emit Compounded(msg.sender, pending, bonus);
    }
    
    // Get user stake details
    function getStakeDetails(address _user) external view returns (
        uint256 stakedAmount,
        uint256 pendingRewards,
        uint256 lockEndTime,
        bool isLocked,
        uint256 penaltyIfWithdrawNow
    ) {
        StakeInfo storage user = stakes[_user];
        stakedAmount = user.amount;
        pendingRewards = pendingReward(_user);
        lockEndTime = user.lockEndTime;
        isLocked = block.timestamp < user.lockEndTime;
        penaltyIfWithdrawNow = isLocked ? (user.amount * earlyWithdrawPenalty) / 100 : 0;
    }
    
    // Safe transfer function
    function safeQuickTransfer(address _to, uint256 _amount) internal {
        uint256 quickBal = quickToken.balanceOf(address(this)) - totalStaked;
        if (_amount > quickBal) {
            quickToken.transfer(_to, quickBal);
        } else {
            quickToken.transfer(_to, _amount);
        }
    }
    
    // Owner functions
    function setRewardRate(uint256 _rewardRate) external onlyOwner {
        updatePool();
        rewardRate = _rewardRate;
        emit RewardRateUpdated(_rewardRate);
    }
    
    function setParameters(
        uint256 _minStake,
        uint256 _maxStake,
        uint256 _lockPeriod,
        uint256 _earlyWithdrawPenalty,
        uint256 _compoundBonus
    ) external onlyOwner {
        minStake = _minStake;
        maxStake = _maxStake;
        lockPeriod = _lockPeriod;
        earlyWithdrawPenalty = _earlyWithdrawPenalty;
        compoundBonus = _compoundBonus;
        emit ParametersUpdated(_minStake, _maxStake, _lockPeriod);
    }
    
    // Fund contract with rewards
    function fundRewards(uint256 _amount) external {
        require(quickToken.transferFrom(msg.sender, address(this), _amount), "Transfer failed");
    }
    
    // Emergency withdraw (owner only, for stuck tokens)
    function emergencyWithdrawRewards(uint256 _amount) external onlyOwner {
        uint256 available = quickToken.balanceOf(address(this)) - totalStaked;
        require(_amount <= available, "Cannot withdraw staked tokens");
        quickToken.transfer(owner, _amount);
    }
    
    function transferOwnership(address _newOwner) external onlyOwner {
        require(_newOwner != address(0), "Invalid address");
        owner = _newOwner;
    }
}
