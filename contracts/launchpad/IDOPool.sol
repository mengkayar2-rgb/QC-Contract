// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title IDOPool - DackieSwap Style with Overflow Method
 * @notice IDO Pool for Monad Network with Overflow mechanism and Linear Vesting
 * @dev Users can deposit more than hardcap, allocation is calculated proportionally
 * @custom:network Monad Mainnet (Chain ID: 143)
 * @custom:native-token MON
 * 
 * ══════════════════════════════════════════════════════════════════
 * OVERFLOW METHOD EXPLANATION:
 * ══════════════════════════════════════════════════════════════════
 * 
 * If Total Committed > HardCap:
 *   - User does NOT get all tokens according to deposit
 *   - Allocation calculated: (UserDeposit / TotalCommitted) * HardCap
 *   - Remaining deposit is returned as REFUND
 * 
 * Example:
 *   HardCap = 100 MON, Tokens for sale = 1,000,000 TOKEN
 *   User A deposits 50 MON, User B deposits 150 MON
 *   Total Committed = 200 MON (2x HardCap = 200% Overflow)
 *   
 *   User A allocation:
 *     - Effective: (50/200) * 100 = 25 MON worth
 *     - Tokens: (25/100) * 1,000,000 = 250,000 TOKEN
 *     - Refund: 50 - 25 = 25 MON
 *   
 *   User B allocation:
 *     - Effective: (150/200) * 100 = 75 MON worth
 *     - Tokens: (75/100) * 1,000,000 = 750,000 TOKEN
 *     - Refund: 150 - 75 = 75 MON
 * ══════════════════════════════════════════════════════════════════
 */
contract IDOPool is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    // ═══════════════════════════════════════════════════════════════
    // ENUMS & STRUCTS
    // ═══════════════════════════════════════════════════════════════
    
    enum PoolType { PUBLIC, PRIVATE }
    enum PoolStatus { PENDING, ACTIVE, FINALIZED, CANCELLED }
    
    struct UserInfo {
        uint256 deposited;        // Total MON deposited by user
        uint256 allocation;       // Tokens allocated (after overflow calc)
        uint256 refundAmount;     // MON to be refunded
        uint256 claimedAmount;    // Tokens already claimed
        bool hasClaimedRefund;    // Has claimed refund?
    }
    
    struct VestingSchedule {
        uint256 tgePercent;       // % tokens unlocked at TGE (basis points, 10000 = 100%)
        uint256 cliffDuration;    // Wait time before vesting starts (seconds)
        uint256 vestingDuration;  // Total vesting duration (seconds)
    }

    // ═══════════════════════════════════════════════════════════════
    // STATE VARIABLES
    // ═══════════════════════════════════════════════════════════════
    
    // Pool Info
    string public name;
    PoolType public poolType;
    PoolStatus public status;
    
    // Tokens
    IERC20 public saleToken;      // Token being sold
    IERC20 public paymentToken;   // Payment token (WMON/USDC), address(0) = native MON
    bool public isNativePayment;  // true = pay with native MON
    
    // Monad Network Constants
    // WMON Address: 0x3bd359C1119dA7Da1D913D1C4D2B7c461115433A
    
    // Sale Parameters (in MON or payment token)
    uint256 public hardCap;           // Maximum MON to be collected
    uint256 public softCap;           // Minimum MON for success
    uint256 public tokensForSale;     // Total tokens for sale
    uint256 public tokenPrice;        // Price per token (in MON, 18 decimals)
    
    // Time
    uint256 public startTime;
    uint256 public endTime;
    uint256 public tgeTime;           // Token Generation Event time
    
    // Vesting
    VestingSchedule public vesting;
    
    // Tier System (for Private Sale)
    address public tierContract;      // Contract to check user tier
    uint256 public requiredTier;      // Minimum tier to participate
    
    // Tracking
    uint256 public totalCommitted;    // Total MON deposited
    uint256 public totalParticipants;
    mapping(address => UserInfo) public userInfo;
    address[] public participants;
    
    // Whitelist (for Private Sale)
    mapping(address => bool) public whitelist;
    bool public whitelistEnabled;
    
    // Platform fee
    uint256 public platformFee;       // Basis points (250 = 2.5%)
    address public feeRecipient;

    // ═══════════════════════════════════════════════════════════════
    // EVENTS
    // ═══════════════════════════════════════════════════════════════
    
    event Deposited(address indexed user, uint256 amountMON, uint256 totalCommitted);
    event Finalized(uint256 totalRaisedMON, uint256 totalParticipants, bool success);
    event TokensClaimed(address indexed user, uint256 amount, uint256 remaining);
    event RefundClaimed(address indexed user, uint256 amountMON);
    event Cancelled(uint256 timestamp);
    event WhitelistUpdated(address[] users, bool status);

    // ═══════════════════════════════════════════════════════════════
    // MODIFIERS
    // ═══════════════════════════════════════════════════════════════
    
    modifier onlyActive() {
        require(status == PoolStatus.ACTIVE, "Pool not active");
        require(block.timestamp >= startTime, "Sale not started");
        require(block.timestamp <= endTime, "Sale ended");
        _;
    }
    
    modifier onlyFinalized() {
        require(status == PoolStatus.FINALIZED, "Pool not finalized");
        _;
    }

    // ═══════════════════════════════════════════════════════════════
    // CONSTRUCTOR
    // ═══════════════════════════════════════════════════════════════
    
    /**
     * @notice Deploy new IDO Pool on Monad Network
     * @param _name Project name
     * @param _saleToken Address of token being sold
     * @param _paymentToken Payment token address (address(0) for native MON)
     * @param _hardCap Maximum MON to collect
     * @param _softCap Minimum MON for IDO success
     * @param _tokensForSale Total tokens for sale
     * @param _startTime Unix timestamp for sale start
     * @param _endTime Unix timestamp for sale end
     * @param _poolType PUBLIC or PRIVATE
     */
    constructor(
        string memory _name,
        address _saleToken,
        address _paymentToken,
        uint256 _hardCap,
        uint256 _softCap,
        uint256 _tokensForSale,
        uint256 _startTime,
        uint256 _endTime,
        PoolType _poolType
    ) {
        require(_saleToken != address(0), "Invalid sale token");
        require(_hardCap > 0 && _softCap > 0, "Invalid caps");
        require(_softCap <= _hardCap, "Soft > Hard");
        require(_tokensForSale > 0, "Invalid token amount");
        require(_startTime > block.timestamp, "Invalid start");
        require(_endTime > _startTime, "Invalid end");
        
        name = _name;
        saleToken = IERC20(_saleToken);
        
        // If _paymentToken = address(0), use native MON
        if (_paymentToken == address(0)) {
            isNativePayment = true;
        } else {
            paymentToken = IERC20(_paymentToken);
            isNativePayment = false;
        }
        
        hardCap = _hardCap;
        softCap = _softCap;
        tokensForSale = _tokensForSale;
        tokenPrice = (_hardCap * 1e18) / _tokensForSale; // Price per token in MON
        startTime = _startTime;
        endTime = _endTime;
        poolType = _poolType;
        status = PoolStatus.PENDING;
        
        // Default vesting: 20% TGE, 0 cliff, 180 days linear
        vesting = VestingSchedule({
            tgePercent: 2000,      // 20%
            cliffDuration: 0,
            vestingDuration: 180 days
        });
        
        platformFee = 250; // 2.5%
        feeRecipient = msg.sender;
    }

    // ═══════════════════════════════════════════════════════════════
    // ADMIN FUNCTIONS
    // ═══════════════════════════════════════════════════════════════
    
    /**
     * @notice Activate IDO pool (ensure tokens are deposited first)
     */
    function activate() external onlyOwner {
        require(status == PoolStatus.PENDING, "Not pending");
        uint256 balance = saleToken.balanceOf(address(this));
        require(balance >= tokensForSale, "Deposit tokens first");
        status = PoolStatus.ACTIVE;
    }
    
    /**
     * @notice Set vesting schedule
     * @param _tgePercent Percentage unlocked at TGE (basis points)
     * @param _cliffDuration Cliff duration in seconds
     * @param _vestingDuration Vesting duration in seconds
     */
    function setVesting(
        uint256 _tgePercent,
        uint256 _cliffDuration,
        uint256 _vestingDuration
    ) external onlyOwner {
        require(status == PoolStatus.PENDING, "Already active");
        require(_tgePercent <= 10000, "TGE > 100%");
        vesting = VestingSchedule(_tgePercent, _cliffDuration, _vestingDuration);
    }
    
    function setTierRequirement(address _tierContract, uint256 _requiredTier) external onlyOwner {
        require(status == PoolStatus.PENDING, "Already active");
        tierContract = _tierContract;
        requiredTier = _requiredTier;
    }
    
    function updateWhitelist(address[] calldata _users, bool _status) external onlyOwner {
        for (uint256 i = 0; i < _users.length; i++) {
            whitelist[_users[i]] = _status;
        }
        emit WhitelistUpdated(_users, _status);
    }
    
    function setWhitelistEnabled(bool _enabled) external onlyOwner {
        whitelistEnabled = _enabled;
    }
    
    function setTGETime(uint256 _tgeTime) external onlyOwner {
        require(_tgeTime >= endTime, "TGE before end");
        tgeTime = _tgeTime;
    }
    
    function setFeeRecipient(address _feeRecipient) external onlyOwner {
        require(_feeRecipient != address(0), "Invalid address");
        feeRecipient = _feeRecipient;
    }

    // ═══════════════════════════════════════════════════════════════
    // USER FUNCTIONS
    // ═══════════════════════════════════════════════════════════════
    
    /**
     * @notice Deposit MON to IDO pool
     * @param _amount Amount to deposit (ignored if native MON payment)
     * @dev Overflow is allowed - users can deposit more than hardcap
     * 
     * For native MON: send MON via msg.value
     * For ERC20 (WMON/USDC): approve first, then call with _amount
     */
    function deposit(uint256 _amount) external payable nonReentrant onlyActive {
        // Private pool checks
        if (poolType == PoolType.PRIVATE) {
            if (whitelistEnabled) {
                require(whitelist[msg.sender], "Not whitelisted");
            }
            if (tierContract != address(0)) {
                require(_checkTier(msg.sender), "Tier too low");
            }
        }
        
        uint256 amount;
        if (isNativePayment) {
            // Pay with native MON
            amount = msg.value;
            require(amount > 0, "Send MON to deposit");
        } else {
            // Pay with ERC20 (WMON/USDC)
            amount = _amount;
            require(amount > 0, "Zero amount");
            require(msg.value == 0, "No MON needed for ERC20");
            paymentToken.safeTransferFrom(msg.sender, address(this), amount);
        }
        
        UserInfo storage user = userInfo[msg.sender];
        
        // Track new participant
        if (user.deposited == 0) {
            participants.push(msg.sender);
            totalParticipants++;
        }
        
        user.deposited += amount;
        totalCommitted += amount;
        
        emit Deposited(msg.sender, amount, totalCommitted);
    }
    
    /**
     * @notice Deposit native MON directly (shortcut)
     */
    function depositMON() external payable nonReentrant onlyActive {
        require(isNativePayment, "Use deposit() for ERC20");
        require(msg.value > 0, "Send MON");
        
        // Private pool checks
        if (poolType == PoolType.PRIVATE) {
            if (whitelistEnabled) {
                require(whitelist[msg.sender], "Not whitelisted");
            }
            if (tierContract != address(0)) {
                require(_checkTier(msg.sender), "Tier too low");
            }
        }
        
        UserInfo storage user = userInfo[msg.sender];
        
        if (user.deposited == 0) {
            participants.push(msg.sender);
            totalParticipants++;
        }
        
        user.deposited += msg.value;
        totalCommitted += msg.value;
        
        emit Deposited(msg.sender, msg.value, totalCommitted);
    }

    /**
     * @notice Finalize IDO and calculate allocations with Overflow method
     * @dev Can only be called after sale ends
     * 
     * ══════════════════════════════════════════════════════════════
     * OVERFLOW CALCULATION (in MON):
     * ══════════════════════════════════════════════════════════════
     * 
     * If totalCommitted <= hardCap:
     *   - No overflow
     *   - User gets tokens according to MON deposit
     *   - No refund
     * 
     * If totalCommitted > hardCap:
     *   - Overflow exists
     *   - effectiveAmount = (userDeposit * hardCap) / totalCommitted
     *   - refund = userDeposit - effectiveAmount (in MON)
     *   - tokenAllocation = (effectiveAmount * tokensForSale) / hardCap
     * ══════════════════════════════════════════════════════════════
     */
    function finalize() external onlyOwner {
        require(status == PoolStatus.ACTIVE, "Not active");
        require(block.timestamp > endTime, "Sale not ended");
        
        bool success = totalCommitted >= softCap;
        
        if (success) {
            // Calculate allocations for all participants
            _calculateAllocations();
            
            // Transfer platform fee (in MON or payment token)
            uint256 effectiveRaised = totalCommitted > hardCap ? hardCap : totalCommitted;
            uint256 fee = (effectiveRaised * platformFee) / 10000;
            uint256 projectAmount = effectiveRaised - fee;
            
            if (isNativePayment) {
                // Transfer native MON
                (bool sent1, ) = payable(feeRecipient).call{value: fee}("");
                require(sent1, "Fee transfer failed");
                (bool sent2, ) = payable(owner()).call{value: projectAmount}("");
                require(sent2, "Project transfer failed");
            } else {
                paymentToken.safeTransfer(feeRecipient, fee);
                paymentToken.safeTransfer(owner(), projectAmount);
            }
            
            // Return unsold tokens if under hardcap
            if (totalCommitted < hardCap) {
                uint256 unsoldTokens = tokensForSale - ((totalCommitted * tokensForSale) / hardCap);
                if (unsoldTokens > 0) {
                    saleToken.safeTransfer(owner(), unsoldTokens);
                }
            }
        }
        
        status = PoolStatus.FINALIZED;
        if (tgeTime == 0) tgeTime = block.timestamp;
        
        emit Finalized(totalCommitted, totalParticipants, success);
    }
    
    /**
     * @dev Internal: Calculate allocations for all participants with Overflow method
     */
    function _calculateAllocations() internal {
        bool hasOverflow = totalCommitted > hardCap;
        
        for (uint256 i = 0; i < participants.length; i++) {
            address participant = participants[i];
            UserInfo storage user = userInfo[participant];
            
            if (user.deposited == 0) continue;
            
            if (hasOverflow) {
                // ══════════════════════════════════════════════════════
                // OVERFLOW FORMULA (MON):
                // ══════════════════════════════════════════════════════
                // effectiveAmount = (userDeposit * hardCap) / totalCommitted
                // 
                // Example: User deposits 150 MON, hardCap 100 MON, total 200 MON
                // effectiveAmount = (150 * 100) / 200 = 75 MON
                // refund = 150 - 75 = 75 MON returned
                // ══════════════════════════════════════════════════════
                
                uint256 effectiveAmount = (user.deposited * hardCap) / totalCommitted;
                user.refundAmount = user.deposited - effectiveAmount;
                
                // Token allocation based on effective MON amount
                user.allocation = (effectiveAmount * tokensForSale) / hardCap;
            } else {
                // No overflow - user gets tokens proportional to MON deposit
                user.allocation = (user.deposited * tokensForSale) / hardCap;
                user.refundAmount = 0;
            }
        }
    }

    /**
     * @notice Claim tokens with linear vesting
     */
    function claim() external nonReentrant onlyFinalized {
        require(totalCommitted >= softCap, "Soft cap not reached");
        require(block.timestamp >= tgeTime, "TGE not started");
        
        UserInfo storage user = userInfo[msg.sender];
        require(user.allocation > 0, "No allocation");
        
        uint256 claimable = _getClaimableAmount(msg.sender);
        require(claimable > 0, "Nothing to claim");
        
        user.claimedAmount += claimable;
        saleToken.safeTransfer(msg.sender, claimable);
        
        emit TokensClaimed(msg.sender, claimable, user.allocation - user.claimedAmount);
    }

    /**
     * @notice Claim MON refund (for overflow or failed sale)
     */
    function claimRefund() external nonReentrant onlyFinalized {
        UserInfo storage user = userInfo[msg.sender];
        
        uint256 refundAmount;
        
        if (totalCommitted < softCap) {
            // Sale failed - full MON refund
            require(user.deposited > 0, "No deposit");
            require(!user.hasClaimedRefund, "Already claimed");
            refundAmount = user.deposited;
        } else {
            // Sale success - overflow refund only
            require(user.refundAmount > 0, "No refund");
            require(!user.hasClaimedRefund, "Already claimed");
            refundAmount = user.refundAmount;
        }
        
        user.hasClaimedRefund = true;
        
        if (isNativePayment) {
            // Refund native MON
            (bool sent, ) = payable(msg.sender).call{value: refundAmount}("");
            require(sent, "MON refund failed");
        } else {
            paymentToken.safeTransfer(msg.sender, refundAmount);
        }
        
        emit RefundClaimed(msg.sender, refundAmount);
    }

    /**
     * @notice Cancel IDO (only before finalize)
     */
    function cancel() external onlyOwner {
        require(status != PoolStatus.FINALIZED, "Already finalized");
        status = PoolStatus.CANCELLED;
        
        uint256 balance = saleToken.balanceOf(address(this));
        if (balance > 0) {
            saleToken.safeTransfer(owner(), balance);
        }
        
        emit Cancelled(block.timestamp);
    }

    // ═══════════════════════════════════════════════════════════════
    // VIEW FUNCTIONS
    // ═══════════════════════════════════════════════════════════════
    
    function _getClaimableAmount(address _user) internal view returns (uint256) {
        UserInfo storage user = userInfo[_user];
        if (user.allocation == 0) return 0;
        
        uint256 totalVested = _getVestedAmount(_user);
        return totalVested - user.claimedAmount;
    }
    
    /**
     * @notice Calculate total vested tokens
     * 
     * ══════════════════════════════════════════════════════════════
     * LINEAR VESTING FORMULA:
     * ══════════════════════════════════════════════════════════════
     * 1. TGE Release: allocation * tgePercent / 10000
     * 2. After cliff: vestedAmount = (allocation - tgeAmount) * timeElapsed / vestingDuration
     * 3. Total vested = tgeAmount + vestedAmount
     * ══════════════════════════════════════════════════════════════
     */
    function _getVestedAmount(address _user) internal view returns (uint256) {
        UserInfo storage user = userInfo[_user];
        if (user.allocation == 0) return 0;
        if (block.timestamp < tgeTime) return 0;
        
        uint256 tgeAmount = (user.allocation * vesting.tgePercent) / 10000;
        
        uint256 vestingStart = tgeTime + vesting.cliffDuration;
        if (block.timestamp < vestingStart) {
            return tgeAmount;
        }
        
        uint256 remainingAllocation = user.allocation - tgeAmount;
        uint256 timeElapsed = block.timestamp - vestingStart;
        
        if (timeElapsed >= vesting.vestingDuration) {
            return user.allocation;
        }
        
        uint256 vestedAmount = (remainingAllocation * timeElapsed) / vesting.vestingDuration;
        return tgeAmount + vestedAmount;
    }
    
    function getClaimableAmount(address _user) external view returns (uint256) {
        return _getClaimableAmount(_user);
    }
    
    function getVestedAmount(address _user) external view returns (uint256) {
        return _getVestedAmount(_user);
    }
    
    function getUserInfo(address _user) external view returns (
        uint256 depositedMON,
        uint256 allocation,
        uint256 refundAmountMON,
        uint256 claimedAmount,
        uint256 claimable,
        bool hasClaimedRefund
    ) {
        UserInfo storage user = userInfo[_user];
        return (
            user.deposited,
            user.allocation,
            user.refundAmount,
            user.claimedAmount,
            _getClaimableAmount(_user),
            user.hasClaimedRefund
        );
    }
    
    function getPoolInfo() external view returns (
        string memory _name,
        PoolType _poolType,
        PoolStatus _status,
        uint256 _hardCapMON,
        uint256 _softCapMON,
        uint256 _totalCommittedMON,
        uint256 _totalParticipants,
        uint256 _startTime,
        uint256 _endTime,
        uint256 _tokensForSale,
        uint256 _tokenPriceMON
    ) {
        return (
            name,
            poolType,
            status,
            hardCap,
            softCap,
            totalCommitted,
            totalParticipants,
            startTime,
            endTime,
            tokensForSale,
            tokenPrice
        );
    }
    
    /**
     * @notice Calculate overflow percentage
     * @return Percentage in basis points (10000 = 100%, 20000 = 200%)
     */
    function getOverflowPercent() external view returns (uint256) {
        if (hardCap == 0) return 0;
        return (totalCommitted * 10000) / hardCap;
    }
    
    /**
     * @notice Estimate tokens user will receive (before finalize)
     * @param _user User address
     * @return estimatedTokens Estimated tokens to receive
     * @return estimatedRefundMON Estimated MON to be refunded
     */
    function estimateAllocation(address _user) external view returns (
        uint256 estimatedTokens,
        uint256 estimatedRefundMON
    ) {
        UserInfo storage user = userInfo[_user];
        if (user.deposited == 0) return (0, 0);
        
        if (totalCommitted <= hardCap) {
            estimatedTokens = (user.deposited * tokensForSale) / hardCap;
            estimatedRefundMON = 0;
        } else {
            uint256 effectiveAmount = (user.deposited * hardCap) / totalCommitted;
            estimatedRefundMON = user.deposited - effectiveAmount;
            estimatedTokens = (effectiveAmount * tokensForSale) / hardCap;
        }
    }
    
    function _checkTier(address _user) internal view returns (bool) {
        if (tierContract == address(0)) return true;
        (bool success, bytes memory data) = tierContract.staticcall(
            abi.encodeWithSignature("getUserTier(address)", _user)
        );
        if (!success) return false;
        uint256 userTier = abi.decode(data, (uint256));
        return userTier >= requiredTier;
    }
    
    /**
     * @notice Emergency withdraw if IDO is cancelled
     */
    function emergencyWithdraw() external nonReentrant {
        require(status == PoolStatus.CANCELLED, "Not cancelled");
        UserInfo storage user = userInfo[msg.sender];
        require(user.deposited > 0, "No deposit");
        require(!user.hasClaimedRefund, "Already withdrawn");
        
        uint256 amount = user.deposited;
        user.hasClaimedRefund = true;
        
        if (isNativePayment) {
            (bool sent, ) = payable(msg.sender).call{value: amount}("");
            require(sent, "MON withdraw failed");
        } else {
            paymentToken.safeTransfer(msg.sender, amount);
        }
    }
    
    // Receive native MON
    receive() external payable {}
}
