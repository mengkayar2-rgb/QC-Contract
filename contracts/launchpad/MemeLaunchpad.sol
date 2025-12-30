// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title MemeSwap Launchpad
 * @notice Multi-token IDO platform for Monad
 * @dev Supports native MON and ERC20 payments (WMON/USDC)
 */
contract MemeLaunchpad is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    // ────────── STRUCTS ──────────
    struct IDO {
        address idoToken;
        string name;
        string description;
        string imageUrl;
        address paymentToken;
        bool isNativePayment;
        uint256 tokenPrice;
        uint256 tokensForSale;
        uint256 tokensSold;
        uint256 softCap;
        uint256 hardCap;
        uint256 minContribution;
        uint256 maxContribution;
        uint256 startTime;
        uint256 endTime;
        uint256 totalRaised;
        uint256 totalContributors;
        address creator;
        bool isActive;
        bool isFinalized;
        bool isWhitelisted;
    }

    struct UserContribution {
        uint256 amount;
        uint256 tokensAllocated;
        bool claimed;
        bool refunded;
    }

    // ────────── STATE ──────────
    IDO[] public idos;
    mapping(uint256 => mapping(address => UserContribution)) public contributions;
    mapping(uint256 => mapping(address => bool)) public whitelist;
    mapping(address => uint256[]) public userParticipatedIDOs;

    uint256 public platformFee = 250; // 2.5%
    uint256 public constant PRECISION = 10000;
    uint256 public constant MAX_FEE = 1000; // 10% max

    // ────────── EVENTS ──────────
    event IDOCreated(uint256 indexed idoId, address indexed idoToken, address indexed creator, string name);
    event Contributed(uint256 indexed idoId, address indexed user, uint256 amount, uint256 tokensAllocated);
    event TokensClaimed(uint256 indexed idoId, address indexed user, uint256 amount);
    event Refunded(uint256 indexed idoId, address indexed user, uint256 amount);
    event IDOFinalized(uint256 indexed idoId, bool success, uint256 totalRaised);
    event WhitelistUpdated(uint256 indexed idoId, address[] users, bool status);
    event PlatformFeeUpdated(uint256 oldFee, uint256 newFee);
    event IDOTokensDeposited(uint256 indexed idoId, uint256 amount);

    // ────────── CONSTRUCTOR ──────────
    constructor() {}

    // ────────── CREATE IDO ──────────
    function createIDO(
        address _idoToken,
        string memory _name,
        string memory _description,
        string memory _imageUrl,
        address _paymentToken,
        bool _isNativePayment,
        uint256 _tokenPrice,
        uint256 _tokensForSale,
        uint256 _softCap,
        uint256 _hardCap,
        uint256 _minContribution,
        uint256 _maxContribution,
        uint256 _startTime,
        uint256 _endTime,
        bool _isWhitelisted
    ) external returns (uint256 idoId) {
        require(_idoToken != address(0), "Invalid IDO token");
        require(_tokenPrice > 0, "Invalid price");
        require(_tokensForSale > 0, "Invalid token amount");
        require(_softCap > 0 && _softCap <= _hardCap, "Invalid caps");
        require(_minContribution > 0 && _minContribution <= _maxContribution, "Invalid contribution limits");
        require(_startTime >= block.timestamp, "Start time in past");
        require(_endTime > _startTime, "End must be after start");

        if (_isNativePayment) {
            require(_paymentToken == address(0), "Native payment uses address(0)");
        } else {
            require(_paymentToken != address(0), "Invalid payment token");
        }

        idoId = idos.length;

        idos.push(IDO({
            idoToken: _idoToken,
            name: _name,
            description: _description,
            imageUrl: _imageUrl,
            paymentToken: _paymentToken,
            isNativePayment: _isNativePayment,
            tokenPrice: _tokenPrice,
            tokensForSale: _tokensForSale,
            tokensSold: 0,
            softCap: _softCap,
            hardCap: _hardCap,
            minContribution: _minContribution,
            maxContribution: _maxContribution,
            startTime: _startTime,
            endTime: _endTime,
            totalRaised: 0,
            totalContributors: 0,
            creator: msg.sender,
            isActive: true,
            isFinalized: false,
            isWhitelisted: _isWhitelisted
        }));

        emit IDOCreated(idoId, _idoToken, msg.sender, _name);
        return idoId;
    }

    // ────────── DEPOSIT IDO TOKENS ──────────
    function depositIDOTokens(uint256 _idoId, uint256 _amount) external {
        IDO storage ido = idos[_idoId];
        require(msg.sender == ido.creator || msg.sender == owner(), "Not authorized");
        require(_amount > 0, "Invalid amount");

        IERC20(ido.idoToken).safeTransferFrom(msg.sender, address(this), _amount);
        emit IDOTokensDeposited(_idoId, _amount);
    }

    // ────────── CONTRIBUTE ──────────
    function contribute(uint256 _idoId, uint256 _amount) external payable nonReentrant {
        IDO storage ido = idos[_idoId];
        
        require(ido.isActive, "IDO not active");
        require(!ido.isFinalized, "IDO finalized");
        require(block.timestamp >= ido.startTime, "IDO not started");
        require(block.timestamp <= ido.endTime, "IDO ended");
        require(_amount >= ido.minContribution, "Below min contribution");
        require(_amount <= ido.maxContribution, "Above max contribution");
        require(ido.totalRaised + _amount <= ido.hardCap, "Exceeds hard cap");

        if (ido.isWhitelisted) {
            require(whitelist[_idoId][msg.sender], "Not whitelisted");
        }

        UserContribution storage userContrib = contributions[_idoId][msg.sender];
        require(userContrib.amount + _amount <= ido.maxContribution, "Exceeds user max");

        // Calculate tokens to allocate
        uint256 tokensToAllocate = (_amount * 1e18) / ido.tokenPrice;
        require(ido.tokensSold + tokensToAllocate <= ido.tokensForSale, "Not enough tokens");

        // Handle payment
        if (ido.isNativePayment) {
            require(msg.value == _amount, "Incorrect MON amount");
        } else {
            require(msg.value == 0, "No MON needed for ERC20 payment");
            IERC20(ido.paymentToken).safeTransferFrom(msg.sender, address(this), _amount);
        }

        // Update state
        if (userContrib.amount == 0) {
            ido.totalContributors++;
            userParticipatedIDOs[msg.sender].push(_idoId);
        }

        userContrib.amount += _amount;
        userContrib.tokensAllocated += tokensToAllocate;
        ido.totalRaised += _amount;
        ido.tokensSold += tokensToAllocate;

        emit Contributed(_idoId, msg.sender, _amount, tokensToAllocate);
    }

    // ────────── CLAIM TOKENS ──────────
    function claimTokens(uint256 _idoId) external nonReentrant {
        IDO storage ido = idos[_idoId];
        require(ido.isFinalized, "IDO not finalized");
        require(ido.totalRaised >= ido.softCap, "Soft cap not reached");

        UserContribution storage userContrib = contributions[_idoId][msg.sender];
        require(userContrib.tokensAllocated > 0, "No tokens to claim");
        require(!userContrib.claimed, "Already claimed");

        userContrib.claimed = true;
        IERC20(ido.idoToken).safeTransfer(msg.sender, userContrib.tokensAllocated);

        emit TokensClaimed(_idoId, msg.sender, userContrib.tokensAllocated);
    }

    // ────────── REFUND (if soft cap not reached) ──────────
    function claimRefund(uint256 _idoId) external nonReentrant {
        IDO storage ido = idos[_idoId];
        require(ido.isFinalized, "IDO not finalized");
        require(ido.totalRaised < ido.softCap, "Soft cap reached, no refund");

        UserContribution storage userContrib = contributions[_idoId][msg.sender];
        require(userContrib.amount > 0, "No contribution");
        require(!userContrib.refunded, "Already refunded");

        uint256 refundAmount = userContrib.amount;
        userContrib.refunded = true;

        if (ido.isNativePayment) {
            payable(msg.sender).transfer(refundAmount);
        } else {
            IERC20(ido.paymentToken).safeTransfer(msg.sender, refundAmount);
        }

        emit Refunded(_idoId, msg.sender, refundAmount);
    }

    // ────────── FINALIZE IDO ──────────
    function finalizeIDO(uint256 _idoId) external {
        IDO storage ido = idos[_idoId];
        require(msg.sender == ido.creator || msg.sender == owner(), "Not authorized");
        require(block.timestamp > ido.endTime, "IDO not ended");
        require(!ido.isFinalized, "Already finalized");

        ido.isFinalized = true;
        ido.isActive = false;

        bool success = ido.totalRaised >= ido.softCap;

        if (success) {
            // Calculate and transfer fees
            uint256 fee = (ido.totalRaised * platformFee) / PRECISION;
            uint256 creatorAmount = ido.totalRaised - fee;

            if (ido.isNativePayment) {
                payable(owner()).transfer(fee);
                payable(ido.creator).transfer(creatorAmount);
            } else {
                IERC20 paymentToken = IERC20(ido.paymentToken);
                paymentToken.safeTransfer(owner(), fee);
                paymentToken.safeTransfer(ido.creator, creatorAmount);
            }

            // Return unsold tokens to creator
            uint256 unsoldTokens = ido.tokensForSale - ido.tokensSold;
            if (unsoldTokens > 0) {
                IERC20(ido.idoToken).safeTransfer(ido.creator, unsoldTokens);
            }
        }

        emit IDOFinalized(_idoId, success, ido.totalRaised);
    }

    // ────────── WHITELIST MANAGEMENT ──────────
    function updateWhitelist(uint256 _idoId, address[] calldata _users, bool _status) external {
        IDO storage ido = idos[_idoId];
        require(msg.sender == ido.creator || msg.sender == owner(), "Not authorized");
        require(ido.isWhitelisted, "IDO not whitelisted");

        for (uint256 i = 0; i < _users.length; i++) {
            whitelist[_idoId][_users[i]] = _status;
        }

        emit WhitelistUpdated(_idoId, _users, _status);
    }

    function isUserWhitelisted(uint256 _idoId, address _user) external view returns (bool) {
        IDO storage ido = idos[_idoId];
        if (!ido.isWhitelisted) return true;
        return whitelist[_idoId][_user];
    }

    // ────────── ADMIN FUNCTIONS ──────────
    function setPlatformFee(uint256 _fee) external onlyOwner {
        require(_fee <= MAX_FEE, "Fee too high");
        uint256 oldFee = platformFee;
        platformFee = _fee;
        emit PlatformFeeUpdated(oldFee, _fee);
    }

    function emergencyWithdraw(address _token, uint256 _amount) external onlyOwner {
        if (_token == address(0)) {
            payable(owner()).transfer(_amount);
        } else {
            IERC20(_token).safeTransfer(owner(), _amount);
        }
    }

    // ────────── VIEW FUNCTIONS ──────────
    function getIDO(uint256 _idoId) external view returns (IDO memory) {
        return idos[_idoId];
    }

    function getIDOCount() external view returns (uint256) {
        return idos.length;
    }

    function getAllIDOs() external view returns (IDO[] memory) {
        return idos;
    }

    function getActiveIDOs() external view returns (IDO[] memory) {
        uint256 activeCount = 0;
        for (uint256 i = 0; i < idos.length; i++) {
            if (idos[i].isActive && !idos[i].isFinalized) activeCount++;
        }

        IDO[] memory activeIDOs = new IDO[](activeCount);
        uint256 index = 0;
        for (uint256 i = 0; i < idos.length; i++) {
            if (idos[i].isActive && !idos[i].isFinalized) {
                activeIDOs[index] = idos[i];
                index++;
            }
        }
        return activeIDOs;
    }

    function getUserContribution(uint256 _idoId, address _user) external view returns (UserContribution memory) {
        return contributions[_idoId][_user];
    }

    function getUserParticipatedIDOs(address _user) external view returns (uint256[] memory) {
        return userParticipatedIDOs[_user];
    }

    function getIDOStatus(uint256 _idoId) external view returns (
        bool isLive,
        bool isEnded,
        bool softCapReached,
        bool hardCapReached,
        uint256 progress
    ) {
        IDO storage ido = idos[_idoId];
        isLive = block.timestamp >= ido.startTime && block.timestamp <= ido.endTime && ido.isActive;
        isEnded = block.timestamp > ido.endTime || ido.isFinalized;
        softCapReached = ido.totalRaised >= ido.softCap;
        hardCapReached = ido.totalRaised >= ido.hardCap;
        progress = ido.hardCap > 0 ? (ido.totalRaised * 10000) / ido.hardCap : 0;
    }

    // Receive MON
    receive() external payable {}
}
