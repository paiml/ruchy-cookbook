#!/usr/bin/env bash
# Generate coverage reports for all recipes
# Target: 85%+ coverage required

set -euo pipefail

CYAN='\033[0;36m'
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
NC='\033[0m'

echo -e "${CYAN}📊 Generating Coverage Reports${NC}"
echo "=============================="
echo ""

mkdir -p docs/quality/coverage-reports
# Absolute: the loop below changes directory into each recipe.
REPORT_DIR="$(pwd)/docs/quality/coverage-reports"

total_coverage=0
recipe_count=0
failed_count=0
min_coverage=85

for recipe_dir in recipes/ch*/recipe-*/; do
    if [ ! -d "$recipe_dir" ]; then
        continue
    fi

    recipe_name=$(basename "$(dirname "$recipe_dir")")/$(basename "$recipe_dir")
    echo -e "${CYAN}Coverage for: $recipe_name${NC}"

    report_file="$REPORT_DIR/${recipe_name//\//-}.txt"
    cd "$recipe_dir"

    if ruchy test --coverage > "$report_file" 2>&1; then
        # Read the percentage only from lines that name coverage (e.g. "Overall Coverage: 92.5%").
        # Zero such lines, a coverage line with other than one percentage, or coverage lines that
        # disagree numerically leave no measured value, which fails the recipe below.
        if ! coverage="$(awk '
            tolower($0) ~ /coverage/ {
                line = $0
                n = gsub(/[0-9]+(\.[0-9]+)?%/, "&", line)
                if (n == 0) next
                if (n != 1) { bad = 1; next }
                match($0, /[0-9]+(\.[0-9]+)?%/)
                text = substr($0, RSTART, RLENGTH - 1)
                count++
                if (count == 1) { first = text; firstnum = text + 0 }
                else if (text + 0 != firstnum) bad = 1
            }
            END { if (count == 0 || bad) exit 1; print first }
        ' "$report_file")"; then
            coverage=""
        fi

        if [ -z "$coverage" ]; then
            echo -e "${RED}❌ Coverage percentage not found in report${NC}"
            failed_count=$((failed_count + 1))
        else
            if (( $(echo "$coverage >= $min_coverage" | bc -l) )); then
                echo -e "${GREEN}✅ Coverage: ${coverage}%${NC}"
            else
                echo -e "${YELLOW}⚠️  Coverage: ${coverage}% (below ${min_coverage}%)${NC}"
            fi

            total_coverage=$(echo "$total_coverage + $coverage" | bc)
            recipe_count=$((recipe_count + 1))
        fi
    else
        echo -e "${RED}❌ Coverage generation failed${NC}"
        failed_count=$((failed_count + 1))
    fi

    cd - > /dev/null
    echo ""
done

# Fail closed: zero measured recipes (anti-vacuity) or any recipe that failed to measure
if [ "$((recipe_count + failed_count))" -eq 0 ]; then
    echo -e "${RED}❌ FAILED: No recipes found (anti-vacuity gate)${NC}" >&2
    exit 1
fi

if [ "$failed_count" -gt 0 ]; then
    echo -e "${RED}❌ FAILED: $failed_count recipe(s) failed coverage generation${NC}" >&2
    exit 1
fi

# Calculate average
if [ $recipe_count -gt 0 ]; then
    avg_coverage=$(echo "scale=2; $total_coverage / $recipe_count" | bc)
    echo "=============================="
    echo -e "${CYAN}Coverage Summary${NC}"
    echo "=============================="
    echo "Average Coverage: ${avg_coverage}%"
    echo "Minimum Required: ${min_coverage}%"

    if (( $(echo "$avg_coverage >= $min_coverage" | bc -l) )); then
        echo -e "${GREEN}✅ Coverage requirement MET${NC}"
        exit 0
    else
        echo -e "${RED}❌ Coverage below requirement${NC}"
        exit 1
    fi
fi
