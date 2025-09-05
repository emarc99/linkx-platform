//SPDX-License-Identifier: MIT
pragma solidity >=0.8.0 <0.9.0;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract ExpenseTracker is AccessControl, ReentrancyGuard {
    bytes32 public constant ORGANIZATION_ROLE = keccak256("ORGANIZATION_ROLE");
    bytes32 public constant AUDITOR_ROLE = keccak256("AUDITOR_ROLE");
    
    struct Expense {
        bytes32 organizationId;
        uint256 amount;
        string currency; // "USD", "GHS", "NGN", etc.
        string category; // "fuel", "advertising", "medical", etc.
        string description;
        string receiptHash; // Filecoin/IPFS hash
        uint256 timestamp;
        address submitter;
        address approver;
        bool verified;
        bool disputed;
    }
    
    mapping(bytes32 => Expense[]) public organizationExpenses;
    mapping(bytes32 => mapping(string => uint256)) public categoryTotals; // orgId => category => total
    mapping(bytes32 => uint256) public totalSpent; // orgId => total spent
    mapping(bytes32 => uint256) public expenseCount; // orgId => number of expenses
    
    uint256 public globalExpenseId;
    mapping(uint256 => Expense) public allExpenses;
    
    event ExpenseLogged(
        bytes32 indexed organizationId,
        uint256 indexed expenseId,
        uint256 amount,
        string currency,
        string category,
        address indexed submitter
    );
    
    event ExpenseVerified(
        bytes32 indexed organizationId,
        uint256 indexed expenseId,
        address indexed verifier
    );
    
    event ExpenseDisputed(
        bytes32 indexed organizationId,
        uint256 indexed expenseId,
        address indexed disputer
    );
    
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(AUDITOR_ROLE, msg.sender);
    }
    
    modifier onlyOrgOwnerOrRole(bytes32 _organizationId) {
        require(
            hasRole(ORGANIZATION_ROLE, msg.sender) ||
            hasRole(AUDITOR_ROLE, msg.sender) ||
            msg.sender == getOrganizationOwner(_organizationId),
            "Not authorized to manage this organization"
        );
        _;
    }
    
    function logExpense(
        bytes32 _organizationId,
        uint256 _amount,
        string memory _currency,
        string memory _category,
        string memory _description,
        string memory _receiptHash
    ) external nonReentrant onlyOrgOwnerOrRole(_organizationId) returns (uint256) {
        require(_amount > 0, "Amount must be greater than 0");
        require(bytes(_currency).length > 0, "Currency cannot be empty");
        require(bytes(_category).length > 0, "Category cannot be empty");
        
        Expense memory newExpense = Expense({
            organizationId: _organizationId,
            amount: _amount,
            currency: _currency,
            category: _category,
            description: _description,
            receiptHash: _receiptHash,
            timestamp: block.timestamp,
            submitter: msg.sender,
            approver: address(0),
            verified: false,
            disputed: false
        });
        
        organizationExpenses[_organizationId].push(newExpense);
        allExpenses[globalExpenseId] = newExpense;
        
        // Update totals
        categoryTotals[_organizationId][_category] += _amount;
        totalSpent[_organizationId] += _amount;
        expenseCount[_organizationId]++;
        
        emit ExpenseLogged(_organizationId, globalExpenseId, _amount, _currency, _category, msg.sender);
        
        globalExpenseId++;
        return globalExpenseId - 1;
    }
    
    function verifyExpense(
        bytes32 _organizationId,
        uint256 _expenseIndex
    ) external onlyRole(AUDITOR_ROLE) {
        require(_expenseIndex < organizationExpenses[_organizationId].length, "Expense does not exist");
        require(!organizationExpenses[_organizationId][_expenseIndex].verified, "Already verified");
        
        organizationExpenses[_organizationId][_expenseIndex].verified = true;
        organizationExpenses[_organizationId][_expenseIndex].approver = msg.sender;
        
        emit ExpenseVerified(_organizationId, _expenseIndex, msg.sender);
    }
    
    function disputeExpense(
        bytes32 _organizationId,
        uint256 _expenseIndex
    ) external {
        require(_expenseIndex < organizationExpenses[_organizationId].length, "Expense does not exist");
        require(!organizationExpenses[_organizationId][_expenseIndex].disputed, "Already disputed");
        
        organizationExpenses[_organizationId][_expenseIndex].disputed = true;
        
        emit ExpenseDisputed(_organizationId, _expenseIndex, msg.sender);
    }
    
    function getOrganizationExpenses(bytes32 _organizationId) 
        external 
        view 
        returns (Expense[] memory) 
    {
        return organizationExpenses[_organizationId];
    }
    
    function getExpensesByCategory(bytes32 _organizationId, string memory _category) 
        external 
        view 
        returns (Expense[] memory) 
    {
        Expense[] memory orgExpenses = organizationExpenses[_organizationId];
        Expense[] memory result = new Expense[](orgExpenses.length);
        uint256 count = 0;
        
        for (uint256 i = 0; i < orgExpenses.length; i++) {
            if (keccak256(bytes(orgExpenses[i].category)) == keccak256(bytes(_category))) {
                result[count] = orgExpenses[i];
                count++;
            }
        }
        
        // Resize array
        Expense[] memory filteredResult = new Expense[](count);
        for (uint256 i = 0; i < count; i++) {
            filteredResult[i] = result[i];
        }
        
        return filteredResult;
    }
    
    function getCategoryTotal(bytes32 _organizationId, string memory _category) 
        external 
        view 
        returns (uint256) 
    {
        return categoryTotals[_organizationId][_category];
    }
    
    function getTotalSpent(bytes32 _organizationId) external view returns (uint256) {
        return totalSpent[_organizationId];
    }
    
    function getExpenseCount(bytes32 _organizationId) external view returns (uint256) {
        return expenseCount[_organizationId];
    }
    
    // This would need to be implemented to get organization owner
    // For now, returning address(0) as placeholder
    function getOrganizationOwner(bytes32 _organizationId) internal pure returns (address) {
        // This should interface with OrganizationRegistry
        return address(0);
    }
    
    function grantOrganizationRole(address _account) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _grantRole(ORGANIZATION_ROLE, _account);
    }
}