# Vendored dependencies

All required Solidity dependencies are ordinary files in `lib/`. No package manager,
submodules, network access, or dependency installation is required to build or test.
Upstream source files are unmodified. `DEPENDENCIES.sha256` records their exact bytes;
check them from the repository root with `sha256sum -c DEPENDENCIES.sha256`.

## openzeppelin-contracts v5.4.0

Source archive: https://codeload.github.com/OpenZeppelin/openzeppelin-contracts/tar.gz/refs/tags/v5.4.0

Archive SHA-256: `b89829be48bc501051002191733268a93ef6e238a4bb65d8fd1cbdf3969050d1`

## forge-std v1.9.7

Source archive: https://codeload.github.com/foundry-rs/forge-std/tar.gz/refs/tags/v1.9.7

Archive SHA-256: `45157353ab49eab01d294565866731e599b32401757229689ee459aa26b7ee94`

OpenZeppelin Contracts supplies only the ERC-20 implementation and its transitive
imports (five Solidity files), with its MIT license. `forge-std` supplies its `src/`
tree for local tests, with its MIT and Apache-2.0 licenses; it is not imported by
the production token. These are pinned releases, not a claim about latest versions.
