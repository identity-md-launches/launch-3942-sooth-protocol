# Sooth Protocol (SOOTH)

`src/SoothToken.sol:SoothToken` is a fixed-supply ERC-20. Its constructor mints
**1,000,000,000 SOOTH** to the immediate deployer (`msg.sender`) once. It uses the
vendored OpenZeppelin Contracts v5.4.0 ERC-20 implementation without transfer overrides.

| Deployment parameter | Value |
| --- | --- |
| Solidity contract | `SoothToken` |
| Token name | `Sooth Protocol` |
| Symbol | `SOOTH` |
| Decimals | `18` |
| Supply, smallest units | `1000000000000000000000000000` (`10^27`) |
| Named constant | `INITIAL_SUPPLY = 1_000_000_000 * 10 ** 18` |
| Constructor arguments | None (`[]`) |
| Deployment value | `0` |
| Initial recipient | Immediate deploying address; the factory in the supplied launch |
| Target chain, per assignment | Robinhood Chain, chain ID `4663` |
| Compiler | Solidity `0.8.26` |
| EVM / optimizer | Cancun / enabled, 200 runs |
| Bytecode metadata hash | `none` |

The token has no owner, minting entry point, burn entry point, fees, rebasing,
blacklist, pause, confiscation, proxy, initializer, or upgrade mechanism. No
constructor arguments, external contracts, or post-deployment settings are needed.
The constructor makes no external calls. There are no linked libraries.

## Build and check

Run from the repository root with Foundry and Solidity 0.8.26 installed:

```sh
forge build
FOUNDRY_FUZZ_SEED=0x3921711d255720a34d7a2d38419ca905f1f7e470b09fe228cd746a254d76ba5c forge test
forge fmt --check
sha256sum -c DEPENDENCIES.sha256
```

Dependencies and their licenses are included as ordinary files under `lib/`.
See [DEPENDENCIES.md](DEPENDENCIES.md) for pinned versions and checksums. No
dependency downloads, RPC, wallet, environment reads in tests, FFI, or filesystem
cheatcodes are required. Foundry uses the installed compiler matching the pinned
version; no compiler executable is included in the repository.

The tests cover metadata, the single mint event, exact transfers, zero and full
amounts, self-transfers, contract recipients without callbacks, approvals and
revocation, finite and infinite allowances, and event semantics. Failure tests
check zero recipients/spenders, insufficient balances/allowances, atomic rollback,
unauthorized movement of holder funds, unsupported admin calls, and native currency.
Fuzzing runs 1,024 cases per fuzz test. The stateful invariant runs 256 sequences of
128 operations and compares all actor balances and allowances against an
independent ledger after mixed successful and rejected operations.

Factory tests deploy the real token through CREATE2 and check supply ownership,
distribution, claims, and transfers in both directions through a custody contract.
These are local token-flow tests: the custody fixture does not implement a DEX.
The supplied protected Uniswap v4 and owner harnesses reference launch-system
files and configuration not included in this repository; the independent launch
verifier runs those integration checks. The fixtures under `test/` are not launch
contracts.

## ERC-20 behavior and assumptions

- Transfers deliver exactly the specified amount. No address needs an exemption.
- Successful `transfer`, `approve`, and `transferFrom` calls return `true`;
  invalid operations revert with OpenZeppelin's ERC-6093 custom errors.
- Zero-value transfers to nonzero recipients are valid and emit `Transfer`.
  Sending to the zero address is rejected, including zero-value transfers.
- `approve` replaces the existing allowance. A zero approval revokes it.
  The zero spender is rejected. Approvals do not require a positive balance.
- `transferFrom` requires allowance even when the caller is the token holder.
  Finite allowances decrease; `type(uint256).max` allowances remain unchanged.
  Failed transfers revert allowance changes too. OpenZeppelin v5 emits
  `Transfer`, but no additional `Approval`, when spending an allowance.
- Holders control their balances and approvals. The deployer has no privilege
  after receiving the initial supply. Metadata and total supply cannot change.
- Amounts are integers in units of `10^-18 SOOTH`. There are no time, oracle,
  randomness, block-number, bridge, or chain-specific precompile dependencies.
- Ordinary native-currency transfers revert. There is no asset recovery function;
  tokens sent to this token's own address, or to an incapable recipient, can be
  permanently inaccessible. Such transfers do not reduce `totalSupply`.

## Deployment and launch handoff

Build `SoothToken` using the root configuration. Hand its creation bytecode to the
launch system with no appended constructor arguments and no native currency.
The resulting artifact is `out/SoothToken.sol/SoothToken.json`. The deployer must
deploy that concrete contract directly, not a proxy or another derived contract.
The launch system chooses the address/salt. No address or signer is hardcoded.

For factory deployment, the **factory receives all `10^27` units**, not the
transaction origin or requester. Allocation occurs after construction, through
ordinary transfers made by the launch factory. The token does not distribute,
reserve, or separately mint any launch share.

The supplied launch economics are recorded here for the separate manifest step;
they are not token fees or token configuration:

| Launch input | Assignment value |
| --- | --- |
| Application contracts | None |
| Paired currency | IMD, `0x5f7bb59365ce557c26dbcaa4ee9d39a4b95b7127` (18 decimals, per brief) |
| Pool fee | `12500` (1.25% DEX fee) |
| Tick spacing | `60` |
| Pool initial-price field | `79228162514264337593543950336` |
| `economics.poolBps` | `8000` (80% of total supply) |
| `economics.initialMarketCapWei` | `16276000000000000000000` (paired-currency minor units) |
| `economics.remainderTo` | `0x612a9bb008e16ef2d24f41dae9fc661831d93367` |
| Swarm allocation | 10% to the factory-managed distributor |
| Remainder allocation | 10% to the specified remainder recipient |

The launch system derives the actual opening pool price from the supplied market
cap, supply, and token address. The pool, distributor, and manifest are external
launch responsibilities. This project does not include `launch.json`, deployment
transactions, a broadcast script, or keys. The assignment-supplied chain and pair
are recorded as launch inputs, not claims of live RPC verification.

## After launch

There are no owner settings, maintenance transactions, privileged operators, or
upgrade keys. The launch operator is responsible for verifying the deployed
source/bytecode, chain, token metadata, total supply, initial factory balance, and
subsequent allocation and pool transactions. Independent adversarial review and
the protected launch integration checks remain release responsibilities; passing
these local tests is not an independent security audit.

Holders are responsible for recipient correctness and spender approvals. Prefer
bounded approvals; when replacing an existing nonzero allowance, first revoke
it and wait for confirmation to reduce the standard ERC-20 allowance-change race.
Revocation cannot reverse a spend that has already executed. Wallets and indexers
must use 18 decimals and read `allowance` rather than assuming every spend emits
an `Approval` event. Supply immutability also means there is no administrator who
can recover lost tokens, freeze an account, or repair the deployed contract.
