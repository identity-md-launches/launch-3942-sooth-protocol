// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {SoothToken} from "../src/SoothToken.sol";

/// @dev Test fixture only. Models a contract that holds and forwards ERC-20 tokens.
contract TokenCustodianFixture {
    function send(SoothToken token, address to, uint256 amount) external {
        require(token.transfer(to, amount), "transfer failed");
    }
}

/// @dev Test fixture only. Deploys via CREATE2 as the launch factory does.
contract TokenFactoryFixture is TokenCustodianFixture {
    function deploy(bytes32 salt) external returns (SoothToken) {
        return new SoothToken{salt: salt}();
    }
}

contract SoothTokenLaunchTest is Test {
    uint256 internal constant SUPPLY = 1_000_000_000_000_000_000_000_000_000;

    TokenFactoryFixture internal factory;
    TokenCustodianFixture internal distributor;
    TokenCustodianFixture internal poolCustodian;
    SoothToken internal token;
    address internal requester;
    address internal claimant;
    address internal trader;
    address internal launchCaller;

    function setUp() public {
        factory = new TokenFactoryFixture();
        distributor = new TokenCustodianFixture();
        poolCustodian = new TokenCustodianFixture();
        requester = makeAddr("requester");
        claimant = makeAddr("claimant");
        trader = makeAddr("trader");
        launchCaller = makeAddr("launch caller");
        vm.prank(launchCaller, launchCaller);
        token = factory.deploy(bytes32(uint256(1)));
    }

    function test_create2MintsOnlyToImmediateDeployer() public view {
        address predicted = address(
            uint160(
                uint256(
                    keccak256(
                        abi.encodePacked(
                            bytes1(0xff),
                            address(factory),
                            bytes32(uint256(1)),
                            keccak256(type(SoothToken).creationCode)
                        )
                    )
                )
            )
        );
        assertEq(address(token), predicted);
        assertEq(token.totalSupply(), SUPPLY);
        assertEq(token.balanceOf(address(factory)), SUPPLY);
        assertEq(token.balanceOf(launchCaller), 0);
        assertEq(token.balanceOf(address(this)), 0);
        assertEq(token.balanceOf(requester), 0);
        assertEq(token.balanceOf(address(distributor)), 0);
        assertEq(token.balanceOf(address(poolCustodian)), 0);
    }

    function test_factoryDistributionAndClaimArriveWhole() public {
        uint256 swarm = SUPPLY / 10;
        uint256 liquidity = SUPPLY * 8 / 10;
        uint256 remainder = SUPPLY - swarm - liquidity;
        factory.send(token, address(distributor), swarm);
        factory.send(token, address(poolCustodian), liquidity);
        factory.send(token, requester, remainder);
        assertEq(token.balanceOf(address(factory)), 0);
        assertEq(token.balanceOf(address(distributor)), swarm);
        assertEq(token.balanceOf(address(poolCustodian)), liquidity);
        assertEq(token.balanceOf(requester), remainder);
        distributor.send(token, claimant, swarm);
        assertEq(token.balanceOf(claimant), swarm);
        assertEq(token.balanceOf(address(distributor)), 0);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_poolCustodyTransfersBothDirectionsWithoutExemption() public {
        uint256 liquidity = SUPPLY * 8 / 10;
        factory.send(token, address(poolCustodian), liquidity);
        poolCustodian.send(token, trader, 12_345 ether);
        assertEq(token.balanceOf(trader), 12_345 ether);
        assertEq(token.balanceOf(address(poolCustodian)), liquidity - 12_345 ether);
        vm.prank(trader);
        assertTrue(token.transfer(address(poolCustodian), 12_345 ether));
        assertEq(token.balanceOf(trader), 0);
        assertEq(token.balanceOf(address(poolCustodian)), liquidity);
        assertEq(token.totalSupply(), SUPPLY);
    }

    function test_factoryNeedsHolderApprovalAfterDistribution() public {
        factory.send(token, claimant, 1 ether);
        vm.prank(address(factory));
        (bool moved,) = address(token).call(abi.encodeCall(token.transferFrom, (claimant, address(factory), 1)));
        assertFalse(moved);
        assertEq(token.balanceOf(claimant), 1 ether);
        vm.prank(claimant);
        assertTrue(token.transfer(trader, 1 ether));
        assertEq(token.balanceOf(trader), 1 ether);
    }
}
