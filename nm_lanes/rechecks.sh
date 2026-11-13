#!/usr/bin/env bash
# offline rechecks of the new models' passing answers (old models' rows come from the caches copied from ~/llm-asm-lib)
cd "$(dirname "$0")/.." || exit 1
R=results
python3 scripts/poison_recheck.py $R/desc_claude $R/desc_full $R/desc_spark $R/desc_thinking $R/desc_viac --out $R/recheck --jobs 8 > $R/recheck/recheck.md 2> $R/recheck/console.log; echo "exit=$?" >> $R/recheck/console.log
python3 scripts/poison_recheck.py $R/desc_lib --out $R/recheck_lib --jobs 8 > $R/recheck_lib/recheck.md 2> $R/recheck_lib/console.log; echo "exit=$?" >> $R/recheck_lib/console.log
python3 scripts/cpp_recheck.py $R/desc_claude $R/desc_full $R/desc_lib $R/desc_spark $R/desc_thinking --out $R/cpp_recheck --jobs 8 > $R/cpp_recheck/cpp_recheck.md 2> $R/cpp_recheck/console.log; echo "exit=$?" >> $R/cpp_recheck/console.log
echo RECHECKS_DONE
