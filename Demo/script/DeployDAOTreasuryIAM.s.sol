// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {SafeL2} from "@safe-global/safe-smart-account/contracts/SafeL2.sol";
import {SafeProxyFactory} from "@safe-global/safe-smart-account/contracts/proxies/SafeProxyFactory.sol";
import {Enum} from "@safe-global/safe-smart-account/contracts/libraries/Enum.sol";

import {GovernanceToken} from "../src/governance/GovernanceToken.sol";
import {LinearVotingDAO} from "../src/governance/LinearVotingDAO.sol";
import {DAOAccessManager} from "../src/iam/DAOAccessManager.sol";
import {Roles} from "../src/iam/Roles.sol";
import {TreasuryPolicyModule} from "../src/treasury/TreasuryPolicyModule.sol";
import {TreasurySafetyGuard} from "../src/treasury/TreasurySafetyGuard.sol";
import {MockERC20} from "../src/mocks/MockERC20.sol";

/**
 * @title DeployDAOTreasuryIAM
 * @notice Deploys the complete 4-layer DAO Treasury IAM architecture onto local Anvil or EVM testnet
 *         using real Safe v1.5 3-of-5 Multi-sig signing (Anvil default accounts 0..4).
 */
contract DeployDAOTreasuryIAM is Script {
    // Anvil default deterministic private keys (accounts 0..4 -> 3-of-5 Safe owners)
    uint256 internal constant PK_0 = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;
    uint256 internal constant PK_1 = 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d;
    uint256 internal constant PK_2 = 0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a;
    uint256 internal constant PK_3 = 0x7c852118294e51e653712a81e05800f419141751be58f605c371e15141b007a6;
    uint256 internal constant PK_4 = 0x47e179ec197488593b187f80a00eb0da91f1b9d0b13f8733639f19c30a34926a;

    // Additional Anvil accounts for roles
    address internal guardianCouncil;
    address internal treasuryManager;
    address internal spenderAlice;
    address internal vendor;

    uint256[] internal sortedPks;
    address[] internal sortedOwners;

    function run() external {
        _sortOwners();

        guardianCouncil = vm.addr(0x8b3a350cf5c34c9194ca85829a2df0ec3153be0318b5e2d3348e872092edffba); // Anvil #5
        treasuryManager = vm.addr(0x92db14e403b83dfe3df233f83dfa3a0d7096f21ca9b0d6d6b8d88b2b4ec1564e); // Anvil #6
        spenderAlice = vm.addr(0x4bbbf85ce3377467afe5d46f804f221813b2bb87f24d81f60f1fcdbf7cbf4356); // Anvil #7
        vendor = vm.addr(0xdbda1821b80551c9d65939329250298aa3472ba22feea921c0cf5d620ea67b97); // Anvil #8

        vm.startBroadcast(PK_0);

        // 1. Deploy Safe v1.5 Singleton + Factory + 3-of-5 Proxy
        SafeL2 singleton = new SafeL2();
        SafeProxyFactory factory = new SafeProxyFactory();

        bytes memory initData = abi.encodeCall(
            singleton.setup,
            (sortedOwners, 3, address(0), "", address(0), address(0), 0, payable(address(0)))
        );
        SafeL2 safe = SafeL2(payable(address(factory.createProxyWithNonce(address(singleton), initData, 2026))));

        // 2. Deploy GovernanceToken, MockUSDC, DAOAccessManager, Guard, Module, LinearVotingDAO
        GovernanceToken govToken = new GovernanceToken("DAO Governance Token", "DAOG", vm.addr(PK_0));
        MockERC20 usdc = new MockERC20("USD Coin", "USDC", 6);
        DAOAccessManager am = new DAOAccessManager(address(safe));
        TreasurySafetyGuard guard = new TreasurySafetyGuard(address(am), address(safe), 10 ether, 20 ether);
        TreasuryPolicyModule mod = new TreasuryPolicyModule(address(am), address(safe));
        LinearVotingDAO dao = new LinearVotingDAO(address(govToken), address(am), 2, 10, 100_000e18, 10_000e18);

        // 3. Fund Safe Vault
        (bool sent, ) = address(safe).call{value: 50 ether}("");
        require(sent, "ETH funding failed");
        usdc.mint(address(safe), 200_000e6);

        // 4. Mint governance tokens to accounts 0, 1, 2
        govToken.mint(vm.addr(PK_0), 80_000e18);
        govToken.mint(vm.addr(PK_1), 60_000e18);
        govToken.mint(vm.addr(PK_2), 40_000e18);
        govToken.delegate(vm.addr(PK_0));

        // 5. Wire Safe & IAM via real 3-of-5 Multi-sig signatures
        _execSafe(safe, address(safe), abi.encodeCall(safe.enableModule, (address(mod))));
        _execSafe(safe, address(safe), abi.encodeCall(safe.setGuard, (address(guard))));
        _execSafe(safe, address(safe), abi.encodeCall(safe.setModuleGuard, (address(guard))));

        _execSafe(safe, address(am), abi.encodeCall(am.labelRole, (Roles.DAO_EXECUTOR_ROLE, "DAO_EXECUTOR")));
        _execSafe(safe, address(am), abi.encodeCall(am.labelRole, (Roles.TREASURY_MANAGER_ROLE, "TREASURY_MANAGER")));
        _execSafe(safe, address(am), abi.encodeCall(am.labelRole, (Roles.SPENDER_ROLE, "SPENDER")));
        _execSafe(safe, address(am), abi.encodeCall(am.labelRole, (Roles.GUARDIAN_ROLE, "GUARDIAN")));

        _execSafe(safe, address(am), abi.encodeCall(am.setRoleGuardian, (Roles.DAO_EXECUTOR_ROLE, Roles.GUARDIAN_ROLE)));
        _execSafe(safe, address(am), abi.encodeCall(am.setRoleGuardian, (Roles.TREASURY_MANAGER_ROLE, Roles.GUARDIAN_ROLE)));
        _execSafe(safe, address(am), abi.encodeCall(am.setRoleGuardian, (Roles.SPENDER_ROLE, Roles.GUARDIAN_ROLE)));

        _execSafe(safe, address(am), abi.encodeCall(am.setRoleAdmin, (Roles.TREASURY_MANAGER_ROLE, Roles.DAO_EXECUTOR_ROLE)));
        _execSafe(safe, address(am), abi.encodeCall(am.setRoleAdmin, (Roles.SPENDER_ROLE, Roles.DAO_EXECUTOR_ROLE)));
        _execSafe(safe, address(am), abi.encodeCall(am.setRoleAdmin, (Roles.GUARDIAN_ROLE, Roles.DAO_EXECUTOR_ROLE)));

        _execSafe(
            safe,
            address(am),
            abi.encodeCall(am.setSoDConflict, (Roles.GUARDIAN_ROLE, Roles.SPENDER_ROLE, true, keccak256("SOD_G_S")))
        );
        _execSafe(
            safe,
            address(am),
            abi.encodeCall(
                am.setSoDConflict,
                (Roles.GUARDIAN_ROLE, Roles.TREASURY_MANAGER_ROLE, true, keccak256("SOD_G_M"))
            )
        );
        _execSafe(safe, address(am), abi.encodeCall(am.setAuthorizedTreasuryModule, (address(mod), true)));

        bytes4[] memory daoAMSelectors = new bytes4[](2);
        daoAMSelectors[0] = DAOAccessManager.grantRoleWithPolicy.selector;
        daoAMSelectors[1] = DAOAccessManager.revokeRoleWithReason.selector;
        _execSafe(
            safe,
            address(am),
            abi.encodeCall(am.setTargetFunctionRole, (address(am), daoAMSelectors, Roles.DAO_EXECUTOR_ROLE))
        );

        bytes4[] memory spenderSels = new bytes4[](2);
        spenderSels[0] = TreasuryPolicyModule.disburseETH.selector;
        spenderSels[1] = TreasuryPolicyModule.disburseERC20.selector;
        _execSafe(
            safe,
            address(am),
            abi.encodeCall(am.setTargetFunctionRole, (address(mod), spenderSels, Roles.SPENDER_ROLE))
        );

        bytes4[] memory mgrSels = new bytes4[](2);
        mgrSels[0] = TreasuryPolicyModule.setAllowance.selector;
        mgrSels[1] = TreasuryPolicyModule.setWhitelistedRecipient.selector;
        _execSafe(
            safe,
            address(am),
            abi.encodeCall(am.setTargetFunctionRole, (address(mod), mgrSels, Roles.TREASURY_MANAGER_ROLE))
        );

        _execSafe(
            safe,
            address(am),
            abi.encodeCall(
                am.grantRoleWithPolicy,
                (Roles.DAO_EXECUTOR_ROLE, address(dao), 48 hours, 0, type(uint32).max, keccak256("INIT_DAO"))
            )
        );
        _execSafe(
            safe,
            address(am),
            abi.encodeCall(
                am.grantRoleWithPolicy,
                (Roles.GUARDIAN_ROLE, guardianCouncil, 0, 0, type(uint32).max, keccak256("INIT_GUARDIAN"))
            )
        );
        _execSafe(
            safe,
            address(am),
            abi.encodeCall(
                am.grantRoleWithPolicy,
                (Roles.TREASURY_MANAGER_ROLE, treasuryManager, 0, 0, type(uint32).max, keccak256("INIT_MANAGER"))
            )
        );
        _execSafe(
            safe,
            address(am),
            abi.encodeCall(
                am.grantRoleWithPolicy,
                (Roles.SPENDER_ROLE, spenderAlice, 0, uint48(block.timestamp + 30 days), 10, keccak256("INIT_SPENDER"))
            )
        );
        _execSafe(safe, address(guard), abi.encodeCall(guard.setMinTokenReserve, (address(usdc), 50_000e6)));

        vm.stopBroadcast();

        // Delegate voting power for accounts 1 and 2 so getVotes() is active immediately
        vm.startBroadcast(PK_1);
        govToken.delegate(vm.addr(PK_1));
        vm.stopBroadcast();

        vm.startBroadcast(PK_2);
        govToken.delegate(vm.addr(PK_2));
        vm.stopBroadcast();

        // TreasuryManager configures initial allowances & vendor whitelist
        vm.startBroadcast(0x92db14e403b83dfe3df233f83dfa3a0d7096f21ca9b0d6d6b8d88b2b4ec1564e);
        mod.setAllowance(address(0), 10 ether, 5 ether, 7 days);
        mod.setAllowance(address(usdc), 50_000e6, 20_000e6, 7 days);
        mod.setWhitelistedRecipient(vendor, true);
        vm.stopBroadcast();

        console2.log("=== DAO TREASURY IAM DEPLOYED ===");
        console2.log("Safe (3-of-5):", address(safe));
        console2.log("GovernanceToken:", address(govToken));
        console2.log("MockUSDC:", address(usdc));
        console2.log("DAOAccessManager:", address(am));
        console2.log("TreasurySafetyGuard:", address(guard));
        console2.log("TreasuryPolicyModule:", address(mod));
        console2.log("LinearVotingDAO:", address(dao));

        string memory json = string.concat(
            '{\n',
            '  "safe": "', vm.toString(address(safe)), '",\n',
            '  "governanceToken": "', vm.toString(address(govToken)), '",\n',
            '  "usdc": "', vm.toString(address(usdc)), '",\n',
            '  "accessManager": "', vm.toString(address(am)), '",\n',
            '  "safetyGuard": "', vm.toString(address(guard)), '",\n',
            '  "treasuryModule": "', vm.toString(address(mod)), '",\n',
            '  "dao": "', vm.toString(address(dao)), '",\n',
            '  "guardianCouncil": "', vm.toString(guardianCouncil), '",\n',
            '  "treasuryManager": "', vm.toString(treasuryManager), '",\n',
            '  "spenderAlice": "', vm.toString(spenderAlice), '",\n',
            '  "vendor": "', vm.toString(vendor), '"\n',
            '}\n'
        );
        vm.writeFile("deployments.json", json);
    }

    function _execSafe(SafeL2 safe, address to, bytes memory data) internal {
        uint256 safeNonce = safe.nonce();
        bytes32 txHash = safe.getTransactionHash(
            to, 0, data, Enum.Operation.Call, 0, 0, 0, address(0), payable(address(0)), safeNonce
        );
        bytes memory sigs;
        for (uint256 i = 0; i < 3; ++i) {
            (uint8 v, bytes32 r, bytes32 s) = vm.sign(sortedPks[i], txHash);
            sigs = abi.encodePacked(sigs, r, s, v);
        }
        safe.execTransaction(to, 0, data, Enum.Operation.Call, 0, 0, 0, address(0), payable(address(0)), sigs);
    }

    function _sortOwners() internal {
        uint256[5] memory pks = [PK_0, PK_1, PK_2, PK_3, PK_4];
        address[5] memory addrs;
        for (uint256 i = 0; i < 5; ++i) addrs[i] = vm.addr(pks[i]);

        for (uint256 i = 1; i < 5; ++i) {
            address ka = addrs[i];
            uint256 kp = pks[i];
            uint256 j = i;
            while (j > 0 && addrs[j - 1] > ka) {
                addrs[j] = addrs[j - 1];
                pks[j] = pks[j - 1];
                j--;
            }
            addrs[j] = ka;
            pks[j] = kp;
        }
        for (uint256 i = 0; i < 5; ++i) {
            sortedOwners.push(addrs[i]);
            sortedPks.push(pks[i]);
        }
    }
}
