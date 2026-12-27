# SOOTH test coverage

The suite tests the deployed `SoothToken` through its public interface. The expected supply is independently specified as `1_000_000_000 * 10**18`, rather than derived from the implementation's constant. It uses the existing vendored dependencies and needs no RPC, environment secrets, or additional installation.

| File | Coverage |
| --- | --- |
| `SoothToken.t.sol` | Metadata, constructor allocation and mint event, transfers and approvals, exact custom errors, rollback, unsupported administrative calls, and runtime restrictions. |
| `SoothTokenFuzz.t.sol` | Exact delivery, arbitrary finite allowances up to `uint256.max - 1`, allowance replacement, insufficient balances/allowances, and invalid recipients. |
| `SoothTokenSequences.t.sol` | Repeated spends, reducing/revoking infinite approval, retrying failed spends, caller versus transaction origin, role aliasing, one-base-unit transfers, split/direct/delegated equivalence, and round trips. |
| `SoothTokenInvariant.t.sol` | Random sequences of twelve actions with four actors and independent balance and allowance ledgers. |
| `SoothTokenLaunch.t.sol` | CREATE2 allocation to the immediate deployer, exact distribution and claim amounts, custody transfers in both directions, and holder authorization. |

The invariant checks every tracked balance and all sixteen owner/spender allowances after each handler call. All transfers stay within the actor set, so their balances must sum to the fixed supply. The zero address and token contract must remain empty in this scenario, zero-spender approvals must remain zero, and metadata must remain unchanged.

The handler combines ordinary transfers and approvals with deliberate failures, revocation, approved overdrafts, entire-balance transfers, and round trips. A constructive approval/spend action selects a funded actor and always spends a positive amount, exercising both finite and infinite allowance paths. Round trips also check intermediate balances so compensating errors cannot hide a wrong first transfer. Unexpected reverts fail the campaign under the repository's existing configuration.

The property selection covers five complementary checks:

- Conservation: the sum of balances equals the constructor supply.
- State transitions: approvals replace prior approval; finite spending consumes it; failures restore it.
- Round trips: sending tokens and returning them restores balances and preserves approvals.
- Authorization and liveness: revoked/exhausted approvals cannot spend, and a funded holder can transfer its entire balance.
- Token semantics: self-transfers preserve balances, zero transfers behave as specified, and exact amounts arrive without fees.

`SoothToken` and its inherited ERC-20 entry points contain no `gasleft()` checks, fixed-gas forwarding, or caught external calls. The conditional wallet-gas-helper requirement therefore has no applicable production entry point.

The launch fixtures exercise token movements only. They do not implement Uniswap pool initialization, seeding, pricing, or swaps. The supplied protected checks cover those integration flows in their separate factory/PoolManager harness; those contracts are not part of this repository's local suite.

Reproduce the local checks with artifacts confined to scratch:

```sh
forge build --offline --out test/scratch/out --cache-path test/scratch/cache
FOUNDRY_FUZZ_SEED=0x3921711d255720a34d7a2d38419ca905f1f7e470b09fe228cd746a254d76ba5c forge test --offline --out test/scratch/out --cache-path test/scratch/cache
```

Fuzz tests run 1,024 cases each. The invariant runs 256 sequences of depth 128. Inline settings are limited to these run/depth bounds; no repository configuration changes are needed.
