#!/usr/bin/env bash

# Test runner for gs function tests
#
# Runs every suite and reports a failing exit status if any of them fail,
# instead of aborting at the first failure.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
overall_status=0

echo "Running gs function tests..."
echo "============================="
echo

# Run bash tests
if [[ -x "${SCRIPT_DIR}/test_gs.bash" ]]; then
    echo "Running bash tests:"
    "${SCRIPT_DIR}/test_gs.bash" || overall_status=1
    echo
else
    echo "bash test script not found or not executable"
    overall_status=1
fi

# Run bash nounset regression tests
if [[ -x "${SCRIPT_DIR}/test_gs_nounset.bash" ]]; then
    echo "Running bash nounset tests:"
    "${SCRIPT_DIR}/test_gs_nounset.bash" || overall_status=1
    echo
else
    echo "bash nounset test script not found or not executable"
    overall_status=1
fi

# Run zsh tests (if zsh is available)
if command -v zsh >/dev/null 2>&1 && [[ -x "${SCRIPT_DIR}/test_gs.zsh" ]]; then
    echo "Running zsh tests:"
    zsh "${SCRIPT_DIR}/test_gs.zsh" || overall_status=1
    echo
else
    echo "zsh not available or zsh test script not executable - skipping zsh tests"
fi

# Run zsh nounset regression tests (if zsh is available)
if command -v zsh >/dev/null 2>&1 && [[ -x "${SCRIPT_DIR}/test_gs_nounset.zsh" ]]; then
    echo "Running zsh nounset tests:"
    zsh "${SCRIPT_DIR}/test_gs_nounset.zsh" || overall_status=1
    echo
else
    echo "zsh not available or zsh nounset test script not executable - skipping zsh nounset tests"
fi

if [[ ${overall_status} -ne 0 ]]; then
    echo "Some tests failed!"
    exit 1
fi

echo "All tests completed!"
