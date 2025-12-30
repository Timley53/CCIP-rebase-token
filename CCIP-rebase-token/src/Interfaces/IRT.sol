// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

interface IRebaseToken {
    function mint(address _to, uint256 _amount, uint256 getGlobalInterestRate) external;
    function burn(address _from, uint256 _amount) external;
    function balanceOf(address _user) external returns (uint256);
    function getGlobalInterestRate() external view returns (uint256);
    function getUserInterestRate(address user) external view returns (uint256);
    function grantMintAndBurnRole(address _account) external;
}
