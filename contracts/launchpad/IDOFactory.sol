// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "./IDOPool.sol";

/**
 * @title IDOFactory - Factory for Deploying IDO Pools
 * @notice Factory contract to create new IDO pools on Monad Network
 * @dev Only admin can create IDOs (adminOnlyMode = true)
 * @custom:network Monad Mainnet (Chain ID: 143)
 * @custom:native-token MON
 */
contract IDOFactory is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ═══════════════════════════════════════════════════════════════
    // STRUCTS
    // ═══════════════════════════════════════════════════════════════

    struct IDOInfo {
        address poolAddress;
        address saleToken;
        address creator;
        string name;
        uint256 hardCap;
        uint256 softCap;
        uint256 startTime;
        uint256 endTime;
        IDOPool.PoolType poolType;
        uint256 createdAt;
        bool isActive;
    }

    struct CreateParams {
        string name;
        address saleToken;
        address paymentToken;
        uint256 hardCap;
        uint256 softCap;
        uint256 tokensForSale;
        uint256 startTime;
        uint256 endTime;
        IDOPool.PoolType poolType;
        uint256 tgePercent;
        uint256 cliffDuration;
        uint256 vestingDuration;
    }

    // ═══════════════════════════════════════════════════════════════
    // STATE VARIABLES
    // ═══════════════════════════════════════════════════════════════

    IDOInfo[] public allIDOs;
    mapping(address => IDOInfo) public idoByAddress;
    mapping(address => address[]) public idosByCreator;
    mapping(address => bool) public isIDOPool;

    uint256 public creationFeeMON;
    uint256 public platformFee;
    address public feeRecipient;
    address public tierContract;

    mapping(address => bool) public allowedPaymentTokens;
    bool public paymentTokenWhitelistEnabled;
    
    // Admin-only mode: if true, only owner can create IDOs
    bool public adminOnlyMode;
    // Allowed creators (when adminOnlyMode is false but whitelist is enabled)
    mapping(address => bool) public allowedCreators;
    bool public creatorWhitelistEnabled;

    address public constant WMON = 0x3bd359C1119dA7Da1D913D1C4D2B7c461115433A;

    // ═══════════════════════════════════════════════════════════════
    // EVENTS
    // ═══════════════════════════════════════════════════════════════

    event IDOCreated(
        uint256 indexed idoId,
        address indexed poolAddress,
        address indexed creator,
        address saleToken,
        string name,
        uint256 hardCap,
        uint256 softCap
    );
    event CreationFeeUpdated(uint256 oldFee, uint256 newFee);
    event PlatformFeeUpdated(uint256 oldFee, uint256 newFee);
    event FeeRecipientUpdated(address oldRecipient, address newRecipient);
    event AdminOnlyModeUpdated(bool enabled);
    event CreatorWhitelistUpdated(address creator, bool allowed);

    // ═══════════════════════════════════════════════════════════════
    // MODIFIERS
    // ═══════════════════════════════════════════════════════════════
    
    modifier canCreateIDO() {
        if (adminOnlyMode) {
            require(msg.sender == owner(), "Only admin can create IDO");
        } else if (creatorWhitelistEnabled) {
            require(allowedCreators[msg.sender] || msg.sender == owner(), "Not allowed to create IDO");
        }
        _;
    }

    // ═══════════════════════════════════════════════════════════════
    // CONSTRUCTOR
    // ═══════════════════════════════════════════════════════════════

    /**
     * @notice Deploy IDOFactory on Monad Network
     * @param _creationFeeMON Fee in MON to create an IDO (18 decimals)
     * @param _platformFee Platform fee in basis points
     * @param _feeRecipient Address to receive fees
     */
    constructor(
        uint256 _creationFeeMON,
        uint256 _platformFee,
        address _feeRecipient
    ) {
        require(_platformFee <= 1000, "Max 10% platform fee");
        require(_feeRecipient != address(0), "Invalid fee recipient");

        creationFeeMON = _creationFeeMON;
        platformFee = _platformFee;
        feeRecipient = _feeRecipient;

        allowedPaymentTokens[address(0)] = true;
        allowedPaymentTokens[WMON] = true;
        
        // Default: only admin can create IDOs
        adminOnlyMode = true;
    }

    // ═══════════════════════════════════════════════════════════════
    // MAIN FUNCTIONS
    // ═══════════════════════════════════════════════════════════════

    /**
     * @notice Create new IDO pool with default vesting (20% TGE, 180 days)
     * @param _name Project name
     * @param _saleToken Address of token being sold
     * @param _paymentToken Payment token address (address(0) for native MON)
     * @param _hardCap Maximum MON to collect
     * @param _softCap Minimum MON for success
     * @param _tokensForSale Total tokens for sale
     * @param _startTime Unix timestamp for sale start
     * @param _endTime Unix timestamp for sale end
     * @param _poolType PUBLIC or PRIVATE
     * @return Pool address of newly created IDO
     */
    function createIDO(
        string memory _name,
        address _saleToken,
        address _paymentToken,
        uint256 _hardCap,
        uint256 _softCap,
        uint256 _tokensForSale,
        uint256 _startTime,
        uint256 _endTime,
        IDOPool.PoolType _poolType
    ) external payable nonReentrant canCreateIDO returns (address) {
        return
            _createIDO(
                CreateParams({
                    name: _name,
                    saleToken: _saleToken,
                    paymentToken: _paymentToken,
                    hardCap: _hardCap,
                    softCap: _softCap,
                    tokensForSale: _tokensForSale,
                    startTime: _startTime,
                    endTime: _endTime,
                    poolType: _poolType,
                    tgePercent: 2000, // 20% default
                    cliffDuration: 0,
                    vestingDuration: 180 days
                })
            );
    }

    /**
     * @notice Create new IDO pool with custom vesting
     * @param _name Project name
     * @param _saleToken Address of token being sold
     * @param _paymentToken Payment token address (address(0) for native MON)
     * @param _hardCap Maximum MON to collect
     * @param _softCap Minimum MON for success
     * @param _tokensForSale Total tokens for sale
     * @param _startTime Unix timestamp for sale start
     * @param _endTime Unix timestamp for sale end
     * @param _poolType PUBLIC or PRIVATE
     * @param _tgePercent Percentage unlocked at TGE (basis points)
     * @param _cliffDuration Cliff duration in seconds
     * @param _vestingDuration Vesting duration in seconds
     * @return Pool address of newly created IDO
     */
    function createIDOWithVesting(
        string memory _name,
        address _saleToken,
        address _paymentToken,
        uint256 _hardCap,
        uint256 _softCap,
        uint256 _tokensForSale,
        uint256 _startTime,
        uint256 _endTime,
        IDOPool.PoolType _poolType,
        uint256 _tgePercent,
        uint256 _cliffDuration,
        uint256 _vestingDuration
    ) external payable nonReentrant canCreateIDO returns (address) {
        return
            _createIDO(
                CreateParams({
                    name: _name,
                    saleToken: _saleToken,
                    paymentToken: _paymentToken,
                    hardCap: _hardCap,
                    softCap: _softCap,
                    tokensForSale: _tokensForSale,
                    startTime: _startTime,
                    endTime: _endTime,
                    poolType: _poolType,
                    tgePercent: _tgePercent,
                    cliffDuration: _cliffDuration,
                    vestingDuration: _vestingDuration
                })
            );
    }

    /**
     * @dev Internal function to create IDO
     */
    function _createIDO(
        CreateParams memory p
    ) internal returns (address poolAddress) {
        require(msg.value >= creationFeeMON, "Insufficient creation fee");

        if (paymentTokenWhitelistEnabled) {
            require(
                allowedPaymentTokens[p.paymentToken],
                "Payment token not allowed"
            );
        }

        require(p.saleToken != address(0), "Invalid sale token");
        require(p.hardCap > 0 && p.softCap > 0, "Invalid caps");
        require(p.softCap <= p.hardCap, "Soft > Hard");
        require(p.tokensForSale > 0, "Invalid token amount");
        require(p.startTime > block.timestamp, "Start in past");
        require(p.endTime > p.startTime, "End before start");
        require(p.tgePercent <= 10000, "TGE > 100%");

        // Deploy new IDO pool
        IDOPool newPool = new IDOPool(
            p.name,
            p.saleToken,
            p.paymentToken,
            p.hardCap,
            p.softCap,
            p.tokensForSale,
            p.startTime,
            p.endTime,
            p.poolType
        );

        poolAddress = address(newPool);

        // Set vesting before transferring ownership
        newPool.setVesting(p.tgePercent, p.cliffDuration, p.vestingDuration);

        // Set fee recipient to factory's fee recipient
        newPool.setFeeRecipient(feeRecipient);

        // Transfer ownership to creator
        newPool.transferOwnership(msg.sender);

        // Store IDO info
        IDOInfo memory info = IDOInfo({
            poolAddress: poolAddress,
            saleToken: p.saleToken,
            creator: msg.sender,
            name: p.name,
            hardCap: p.hardCap,
            softCap: p.softCap,
            startTime: p.startTime,
            endTime: p.endTime,
            poolType: p.poolType,
            createdAt: block.timestamp,
            isActive: true
        });

        allIDOs.push(info);
        idoByAddress[poolAddress] = info;
        idosByCreator[msg.sender].push(poolAddress);
        isIDOPool[poolAddress] = true;

        // Transfer creation fee
        if (msg.value > 0) {
            (bool sent, ) = payable(feeRecipient).call{value: msg.value}("");
            require(sent, "Fee transfer failed");
        }

        emit IDOCreated(
            allIDOs.length - 1,
            poolAddress,
            msg.sender,
            p.saleToken,
            p.name,
            p.hardCap,
            p.softCap
        );
    }

    // ═══════════════════════════════════════════════════════════════
    // ADMIN FUNCTIONS
    // ═══════════════════════════════════════════════════════════════

    /**
     * @notice Set admin-only mode for IDO creation
     * @param _enabled If true, only owner can create IDOs
     */
    function setAdminOnlyMode(bool _enabled) external onlyOwner {
        adminOnlyMode = _enabled;
        emit AdminOnlyModeUpdated(_enabled);
    }

    /**
     * @notice Set creator whitelist mode
     * @param _enabled If true, only whitelisted addresses can create IDOs
     */
    function setCreatorWhitelistEnabled(bool _enabled) external onlyOwner {
        creatorWhitelistEnabled = _enabled;
    }

    /**
     * @notice Add or remove address from creator whitelist
     * @param _creator Address to update
     * @param _allowed Whether address is allowed to create IDOs
     */
    function setAllowedCreator(address _creator, bool _allowed) external onlyOwner {
        allowedCreators[_creator] = _allowed;
        emit CreatorWhitelistUpdated(_creator, _allowed);
    }

    /**
     * @notice Batch update creator whitelist
     * @param _creators Array of addresses
     * @param _allowed Whether addresses are allowed
     */
    function setAllowedCreatorsBatch(address[] calldata _creators, bool _allowed) external onlyOwner {
        for (uint256 i = 0; i < _creators.length; i++) {
            allowedCreators[_creators[i]] = _allowed;
            emit CreatorWhitelistUpdated(_creators[i], _allowed);
        }
    }

    /**
     * @notice Set creation fee in MON
     * @param _feeMON New creation fee
     */
    function setCreationFee(uint256 _feeMON) external onlyOwner {
        uint256 oldFee = creationFeeMON;
        creationFeeMON = _feeMON;
        emit CreationFeeUpdated(oldFee, _feeMON);
    }

    /**
     * @notice Set platform fee percentage
     * @param _fee New platform fee in basis points
     */
    function setPlatformFee(uint256 _fee) external onlyOwner {
        require(_fee <= 1000, "Max 10%");
        uint256 oldFee = platformFee;
        platformFee = _fee;
        emit PlatformFeeUpdated(oldFee, _fee);
    }

    /**
     * @notice Set fee recipient address
     * @param _recipient New fee recipient
     */
    function setFeeRecipient(address _recipient) external onlyOwner {
        require(_recipient != address(0), "Invalid address");
        address oldRecipient = feeRecipient;
        feeRecipient = _recipient;
        emit FeeRecipientUpdated(oldRecipient, _recipient);
    }

    /**
     * @notice Set tier contract for private sales
     * @param _tierContract Tier contract address
     */
    function setTierContract(address _tierContract) external onlyOwner {
        tierContract = _tierContract;
    }

    /**
     * @notice Set allowed payment token
     * @param _token Token address
     * @param _allowed Whether token is allowed
     */
    function setPaymentTokenAllowed(
        address _token,
        bool _allowed
    ) external onlyOwner {
        allowedPaymentTokens[_token] = _allowed;
    }

    /**
     * @notice Enable/disable payment token whitelist
     * @param _enabled Whether whitelist is enabled
     */
    function setPaymentTokenWhitelistEnabled(bool _enabled) external onlyOwner {
        paymentTokenWhitelistEnabled = _enabled;
    }

    /**
     * @notice Emergency withdraw MON from factory
     */
    function emergencyWithdraw() external onlyOwner {
        uint256 balance = address(this).balance;
        require(balance > 0, "No balance");
        (bool sent, ) = payable(owner()).call{value: balance}("");
        require(sent, "Withdraw failed");
    }

    // ═══════════════════════════════════════════════════════════════
    // VIEW FUNCTIONS
    // ═══════════════════════════════════════════════════════════════

    /**
     * @notice Get total number of IDOs created
     */
    function getTotalIDOs() external view returns (uint256) {
        return allIDOs.length;
    }

    /**
     * @notice Get all IDO pools
     */
    function getAllIDOs() external view returns (IDOInfo[] memory) {
        return allIDOs;
    }

    /**
     * @notice Get IDO pools created by specific address
     * @param _creator Creator address
     */
    function getIDOsByCreator(
        address _creator
    ) external view returns (address[] memory) {
        return idosByCreator[_creator];
    }

    /**
     * @notice Get active IDOs (not ended yet)
     */
    function getActiveIDOs() external view returns (IDOInfo[] memory) {
        uint256 count = 0;
        for (uint256 i = 0; i < allIDOs.length; i++) {
            if (allIDOs[i].isActive && block.timestamp <= allIDOs[i].endTime)
                count++;
        }

        IDOInfo[] memory result = new IDOInfo[](count);
        uint256 idx = 0;
        for (uint256 i = 0; i < allIDOs.length; i++) {
            if (allIDOs[i].isActive && block.timestamp <= allIDOs[i].endTime) {
                result[idx++] = allIDOs[i];
            }
        }
        return result;
    }

    /**
     * @notice Get live IDOs (currently in progress)
     */
    function getLiveIDOs() external view returns (IDOInfo[] memory) {
        uint256 count = 0;
        for (uint256 i = 0; i < allIDOs.length; i++) {
            if (
                allIDOs[i].isActive &&
                block.timestamp >= allIDOs[i].startTime &&
                block.timestamp <= allIDOs[i].endTime
            ) count++;
        }

        IDOInfo[] memory result = new IDOInfo[](count);
        uint256 idx = 0;
        for (uint256 i = 0; i < allIDOs.length; i++) {
            if (
                allIDOs[i].isActive &&
                block.timestamp >= allIDOs[i].startTime &&
                block.timestamp <= allIDOs[i].endTime
            ) {
                result[idx++] = allIDOs[i];
            }
        }
        return result;
    }

    /**
     * @notice Get upcoming IDOs (not started yet)
     */
    function getUpcomingIDOs() external view returns (IDOInfo[] memory) {
        uint256 count = 0;
        for (uint256 i = 0; i < allIDOs.length; i++) {
            if (allIDOs[i].isActive && block.timestamp < allIDOs[i].startTime)
                count++;
        }

        IDOInfo[] memory result = new IDOInfo[](count);
        uint256 idx = 0;
        for (uint256 i = 0; i < allIDOs.length; i++) {
            if (
                allIDOs[i].isActive && block.timestamp < allIDOs[i].startTime
            ) {
                result[idx++] = allIDOs[i];
            }
        }
        return result;
    }

    /**
     * @notice Get ended IDOs
     */
    function getEndedIDOs() external view returns (IDOInfo[] memory) {
        uint256 count = 0;
        for (uint256 i = 0; i < allIDOs.length; i++) {
            if (block.timestamp > allIDOs[i].endTime) count++;
        }

        IDOInfo[] memory result = new IDOInfo[](count);
        uint256 idx = 0;
        for (uint256 i = 0; i < allIDOs.length; i++) {
            if (block.timestamp > allIDOs[i].endTime) {
                result[idx++] = allIDOs[i];
            }
        }
        return result;
    }

    /**
     * @notice Get IDO info by index
     * @param _index IDO index
     */
    function getIDOByIndex(
        uint256 _index
    ) external view returns (IDOInfo memory) {
        require(_index < allIDOs.length, "Invalid index");
        return allIDOs[_index];
    }

    /**
     * @notice Get paginated IDOs
     * @param _offset Start index
     * @param _limit Max items to return
     */
    function getIDOsPaginated(
        uint256 _offset,
        uint256 _limit
    ) external view returns (IDOInfo[] memory, uint256 total) {
        total = allIDOs.length;
        if (_offset >= total) return (new IDOInfo[](0), total);

        uint256 end = _offset + _limit > total ? total : _offset + _limit;
        uint256 length = end - _offset;

        IDOInfo[] memory result = new IDOInfo[](length);
        for (uint256 i = 0; i < length; i++) {
            result[i] = allIDOs[_offset + i];
        }
        return (result, total);
    }

    /**
     * @notice Check if address is a valid IDO pool
     * @param _pool Pool address to check
     */
    function isValidIDOPool(address _pool) external view returns (bool) {
        return isIDOPool[_pool];
    }

    // Receive native MON
    receive() external payable {}
}
