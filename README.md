<p align="center"><img src="https://github.com/llvm/circt/blob/main/docs/includes/img/circt-logo.svg" /></p>

# CIRCT Tests

This repository contains various larger-scale tests for the tools provided by the [CIRCT](https://github.com/llvm/circt) project.
Tests are run nightly and for every PR or commit to the main branch of CIRCT.
Test results are stored on a separate [`results`](https://github.com/circt/circt-tests/tree/results) branch.

[![Test](https://github.com/circt/circt-tests/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/circt/circt-tests/actions/workflows/test.yml)

## Getting Started

Clone this repository.
Do not recursively clone the submodules, since not all of _their_ submodules are needed.
Use the provided scripts to only grab the submodules that are necessary.

```bash
utils/update-all.sh

# Verilog frontend tests
verilog/snitch/compile.sh
verilog/e203/compile.sh
verilog/sv-tests/install-deps.sh
verilog/sv-tests/run.sh
```

## Repository Structure

- **cores**: Sources for processor cores and other hardware designs that we keep in this repository for simplicity.
  (All other cores are submodules in _ext_.)
- **ext**: Contains all git submodules used by the test suite.
  These can be external test suites, tests, tools, sources, and more.
- **utils**: Utilities to work with the test suite.
  Contains useful scripts to update only the necessary submodules, among other things.
- **verilog**: Tests for the Verilog frontend of CIRCT.
- **sim**: Simulation tests for Arcilator.

The following temporary directories are created while running builds and tests:

- **build**: Build artifacts such as compiled cores.
- **results**: Test results that should be archived and tracked.
  These can be statistics about failing tests, diagnostics, or performance numbers.
  CI will push the contents of this directory to the `results` branch.

## Cores

### Snitch

The `cores/snitch` directory contains the source code for the [Snitch] RISC-V core.
This is an amalgamated single-file version of the source code that was used as a benchmark for the [LLHD] paper.

[LLHD]: https://arxiv.org/pdf/2004.03494
[Snitch]: https://github.com/pulp-platform/snitch_cluster

## Verilog

### Snitch

The `verilog/snitch/compile.sh` script compiles the Snitch core to the CIRCT core dialects.

### E203

The `verilog/e203/compile.sh` script compiles the [E203] core from the `ext/e203` submodule to MLIR and verifies that only core dialects are used, including LLHD processes.

[E203]: https://github.com/riscv-mcu/e203_hbirdv2

### sv-tests

The `verilog/sv-tests` directory contains scripts to run the [sv-tests] suite through circt-verilog.
Run the `verilog/sv-tests/install-deps.sh` script once on your machine to install the commonly-needed Python and Perl dependencies.
Then use `verilog/sv-tests/run.sh` to run the entire test suite and generate the following interesting files:

- `ext/sv-tests/out/report/index.html` contains an HTML report of all tests, similar to [sv-tests-results].
- `results/sv-tests/segfaults.txt` contains a list of runs that crashed circt-verilog with a stack trace.
- `results/sv-tests/diagnostics.txt` contains a list of runs that produced errors or warnings.
- `results/sv-tests/errors.txt` contains a list of all errors, ranked from most to least common.
- `results/sv-tests/errors-source.txt` contains the same errors as `errors.txt`, each followed by the list of tests that produce it.

Use the `utils/diff-counts.py` script to get a delta between an old and a new `errors.txt` file.
The list of errors is an excellent starting point if you want to contribute to circt-verilog and are looking for the most impactful issues to fix.
Some of these errors can also be produced by Slang, which is often the case if the source code of the test contains issues.
In that case, consider looking at the Slang configuration in `ext/sv-tests/tools/runners/Slang.py` to see if it contains any excludes or special command line arguments that should be added to `ext/sv-tests/tools/runners/circt_verilog.py` as well.

Nirvana is for the `segfaults.txt` and `diagnostics.txt` files both to be empty.
That would indicate that circt-verilog happily compiles _everything_ in sv-tests.
We're not there yet.

The most critical issues to fix are the `segfaults.txt`.
We definitely do not want to have circt-verilog crash on user input.

[sv-tests]: https://github.com/chipsalliance/sv-tests
[sv-tests-results]: https://chipsalliance.github.io/sv-tests-results/
