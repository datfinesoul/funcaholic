#!/usr/bin/env bash

# Regression tests for gs under `set -u` (nounset)
#
# gs is a shell function, so it runs in the calling shell and inherits
# nounset. Associative-array elements for absent keys must be expanded
# with a `:-` default or bash aborts with "unbound variable" before the
# upward _gs walk can reach a parent directory holding the target.
#
# Every target executed here is a harmless script in a synthetic
# repository created in a temporary directory. No real infrastructure
# target (tofu, gs plan, ...) is ever run.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m' # No Color

TOTAL_TESTS=0
PASSED_TESTS=0
FAILED_TESTS=0

# Source the gs function
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/gs.bash"

# Build a synthetic repository:
#   _gs/hello          -> ../_dev/hello   (root target)
#   sub/_gs/nested     -> ../../_dev/nested (nested target, not "hello")
#   sub/deeper/        (cwd for most runs; has no _gs of its own)
TEST_REPO="$(mktemp -d)"
trap 'rm -rf "${TEST_REPO}"' EXIT

mkdir -p "${TEST_REPO}/_dev" "${TEST_REPO}/_gs" \
	"${TEST_REPO}/sub/_gs" "${TEST_REPO}/sub/deeper"

printf '#!/usr/bin/env bash\necho hello-target-output\n' > "${TEST_REPO}/_dev/hello"
printf '#!/usr/bin/env bash\necho nested-target-output\n' > "${TEST_REPO}/_dev/nested"
chmod +x "${TEST_REPO}/_dev/hello" "${TEST_REPO}/_dev/nested"

ln -s ../_dev/hello "${TEST_REPO}/_gs/hello"
ln -s ../../_dev/nested "${TEST_REPO}/sub/_gs/nested"

# Descriptions exercise the dir_descriptions/cmd_descriptions lookups.
# "ghost" names no command, so the backfill loop must not expand an
# unset seen_commands element for it.
printf 'hello = "Say hello"\n' > "${TEST_REPO}/_gs/descriptions.toml"
printf 'nested = "Nested cmd"\nghost = "Not a real command"\n' \
	> "${TEST_REPO}/sub/_gs/descriptions.toml"

git -C "${TEST_REPO}" init -q

echo "Running gs nounset tests..."
echo "============================="

# run_nounset_test <name> <workdir> <expected-substring> [gs-args...]
run_nounset_test() {
	local test_name="$1"
	local workdir="$2"
	local expected="$3"
	shift 3

	TOTAL_TESTS=$((TOTAL_TESTS + 1))
	echo -n "Testing: ${test_name}... "

	local actual_output status
	actual_output=$(
		set -euo pipefail
		cd "${workdir}"
		gs "$@" 2>&1
	)
	status=$?

	if [[ ${status} -eq 0 \
		&& "${actual_output}" == *"${expected}"* \
		&& "${actual_output}" != *"unbound variable"* ]]; then
		echo -e "${GREEN}PASS${NC}"
		PASSED_TESTS=$((PASSED_TESTS + 1))
	else
		echo -e "${RED}FAIL${NC}"
		echo "  Expected substring: ${expected}"
		echo "  Exit status:        ${status}"
		echo "  Actual output:"
		while IFS= read -r output_line; do
			printf '    %s\n' "${output_line}"
		done <<<"${actual_output}"
		FAILED_TESTS=$((FAILED_TESTS + 1))
	fi
}

DEEPER="${TEST_REPO}/sub/deeper"

# 1. Listing with no argument, from a subdirectory.
run_nounset_test "list_from_subdirectory" "${DEEPER}" "hello"

# 1b. Listing from the repository root (empty dirs array).
run_nounset_test "list_from_root" "${TEST_REPO}" "hello"

# 2. Unknown command falls back to the listing.
run_nounset_test "list_for_unknown_command" "${DEEPER}" "hello" nosuchcommand

# 3. Root-level target executed from a subdirectory.
run_nounset_test "execute_root_target" "${TEST_REPO}" "hello-target-output" hello

# 4. Regression case: the walk passes sub/_gs, which holds "nested"
#    but not "hello", and must still reach the root _gs target.
run_nounset_test "execute_root_target_past_nested" "${DEEPER}" \
	"hello-target-output" hello

# 5. Nested target executes from the subdirectory.
run_nounset_test "execute_nested_target" "${DEEPER}" \
	"nested-target-output" nested

# Summary
echo
echo "Test Summary"
echo "============"
echo "Total tests: ${TOTAL_TESTS}"
echo -e "Passed: ${GREEN}${PASSED_TESTS}${NC}"
if [[ ${FAILED_TESTS} -gt 0 ]]; then
	echo -e "Failed: ${RED}${FAILED_TESTS}${NC}"
	exit 1
else
	echo -e "Failed: ${FAILED_TESTS}"
	echo -e "${GREEN}All tests passed!${NC}"
fi
