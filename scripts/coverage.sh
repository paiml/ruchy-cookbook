#!/usr/bin/env bash
# Generate coverage reports for all recipes
# Target: 85%+ coverage required (fail-closed, anti-vacuous, zero-cruft).

set -euo pipefail

CYAN='\033[0;36m'
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
NC='\033[0m'

SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"

run_self_test() {
    local st_dir
    st_dir="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-cookbook-cov-selftest.XXXXXX")"
    local st_failed=0
    local mock_bin="$st_dir/mock_bin"
    mkdir -p "$mock_bin"

    cat > "$mock_bin/ruchy" <<'EOF'
#!/usr/bin/env bash
case "$PWD" in
    *recipe-high*) echo "Total Coverage: 92.5%"; exit 0 ;;
    *recipe-low*) echo "Total Coverage: 40.0%"; exit 0 ;;
    *) echo "error: coverage failed" >&2; exit 1 ;;
esac
EOF
    chmod +x "$mock_bin/ruchy"

    # 1. Empty workspace must fail (anti-vacuity)
    mkdir -p "$st_dir/empty/recipes"
    if (cd "$st_dir/empty" && PATH="$mock_bin:$PATH" bash "$SCRIPT_PATH" >/dev/null 2>&1); then
        echo "SELF-TEST FAIL: 0 recipes exited 0" >&2
        st_failed=$((st_failed + 1))
    fi

    # 2. Mixed workspace (1 high + 1 failing) must fail closed
    mkdir -p "$st_dir/mixed/recipes/ch01/recipe-high" "$st_dir/mixed/recipes/ch01/recipe-fail"
    if (cd "$st_dir/mixed" && PATH="$mock_bin:$PATH" bash "$SCRIPT_PATH" >/dev/null 2>&1); then
        echo "SELF-TEST FAIL: partial failure exited 0" >&2
        st_failed=$((st_failed + 1))
    fi

    # 3. Below-threshold workspace must fail
    mkdir -p "$st_dir/low/recipes/ch01/recipe-low"
    if (cd "$st_dir/low" && PATH="$mock_bin:$PATH" bash "$SCRIPT_PATH" >/dev/null 2>&1); then
        echo "SELF-TEST FAIL: below-threshold coverage exited 0" >&2
        st_failed=$((st_failed + 1))
    fi

    # 4. Passing >=85% workspace must exit 0, save report, and leave no cruft
    mkdir -p "$st_dir/ok/recipes/ch01/recipe-high"
    if ! (cd "$st_dir/ok" && PATH="$mock_bin:$PATH" bash "$SCRIPT_PATH" >/dev/null 2>&1); then
        echo "SELF-TEST FAIL: passing workspace failed" >&2
        st_failed=$((st_failed + 1))
    fi
    if [ ! -f "$st_dir/ok/docs/quality/coverage-reports/ch01-recipe-high.txt" ] \
        || [ -e "$st_dir/ok/recipes/ch01/recipe-high/coverage_output.txt" ]; then
        echo "SELF-TEST FAIL: report missing or coverage_output.txt cruft left behind" >&2
        st_failed=$((st_failed + 1))
    fi

    case "$st_dir" in
        ""|"/"|"/tmp"|"/home"|"/root") ;;
        *) rm -rf "${st_dir:?}" ;;
    esac

    if [ "$st_failed" -ne 0 ]; then
        echo "coverage self-test: FAIL ($st_failed assertion(s) failed)" >&2
        return 1
    fi
    echo "coverage self-test: PASS (4/4 assertions)"
    return 0
}

if [ "${1:-}" = "--self-test" ]; then
    run_self_test
    exit $?
fi

if ! command -v ruchy >/dev/null 2>&1; then
    echo -e "${RED}❌ Error: ruchy not installed (fail-closed)${NC}" >&2
    exit 1
fi

echo -e "${CYAN}📊 Generating Coverage Reports${NC}"
echo "=============================="
echo ""

ROOT_DIR="$(pwd)"
REPORT_DIR="$ROOT_DIR/docs/quality/coverage-reports"
mkdir -p "$REPORT_DIR"

total_coverage="0"
recipe_count=0
failed_count=0
min_coverage=85

shopt -s nullglob
recipe_dirs=(recipes/ch*/recipe-*/)
shopt -u nullglob

for recipe_dir in "${recipe_dirs[@]}"; do
    if [ ! -d "$recipe_dir" ]; then
        continue
    fi

    recipe_name="$(basename "$(dirname "$recipe_dir")")/$(basename "$recipe_dir")"
    report_file="$REPORT_DIR/${recipe_name//\//-}.txt"
    echo -e "${CYAN}Coverage for: $recipe_name${NC}"

    if (cd "$recipe_dir" && ruchy test --coverage > "$report_file" 2>&1); then
        coverage="$(awk 'match($0, /[0-9]+(\.[0-9]+)?%/) { s = substr($0, RSTART, RLENGTH - 1); print s; exit }' "$report_file")"
        if [ -z "$coverage" ]; then
            echo -e "${RED}❌ Coverage percentage not found in output${NC}"
            failed_count=$((failed_count + 1))
        else
            if awk -v c="$coverage" -v m="$min_coverage" 'BEGIN { exit !(c + 0 >= m + 0) }'; then
                echo -e "${GREEN}✅ Coverage: ${coverage}%${NC}"
            else
                echo -e "${YELLOW}⚠️  Coverage: ${coverage}% (below ${min_coverage}%)${NC}"
            fi
            total_coverage="$(awk -v t="$total_coverage" -v c="$coverage" 'BEGIN { printf "%.4f", t + c }')"
            recipe_count=$((recipe_count + 1))
        fi
    else
        echo -e "${RED}❌ Coverage generation failed${NC}"
        failed_count=$((failed_count + 1))
    fi

    echo ""
done

if [ "$((recipe_count + failed_count))" -eq 0 ]; then
    echo -e "${RED}❌ FAILED: No recipes found (anti-vacuity gate)${NC}" >&2
    exit 1
fi

if [ "$failed_count" -gt 0 ]; then
    echo -e "${RED}❌ FAILED: $failed_count recipe(s) failed coverage generation${NC}" >&2
    exit 1
fi

avg_coverage="$(awk -v t="$total_coverage" -v n="$recipe_count" 'BEGIN { printf "%.2f", t / n }')"
echo "=============================="
echo -e "${CYAN}Coverage Summary${NC}"
echo "=============================="
echo "Recipes Measured: $recipe_count"
echo "Average Coverage: ${avg_coverage}%"
echo "Minimum Required: ${min_coverage}%"

if awk -v a="$avg_coverage" -v m="$min_coverage" 'BEGIN { exit !(a + 0 >= m + 0) }'; then
    echo -e "${GREEN}✅ Coverage requirement MET${NC}"
    exit 0
else
    echo -e "${RED}❌ Coverage below requirement${NC}"
    exit 1
fi
