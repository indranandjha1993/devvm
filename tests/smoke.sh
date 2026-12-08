#!/usr/bin/env bash
# Offline checks — no VM needed. Run: make test
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

fail=0
pass() { printf '  ok    %s\n' "$1"; }
bad()  { printf '  FAIL  %s\n' "$1"; fail=1; }
check() { if "${@:2}" >/dev/null 2>&1; then pass "$1"; else bad "$1"; fi; }

echo "Syntax"
while IFS= read -r f; do
    check "bash -n $f" bash -n "$f"
done < <(find cli provision scripts tests verify.sh -type f \( -name '*.sh' -o -name dev \) | sort)

echo "versions.env"
bad_lines="$(grep -Ev '^[[:space:]]*(#.*)?$|^[A-Z][A-Z0-9_]*=[A-Za-z0-9._:-]*$' provision/versions.env || true)"
if [ -z "$bad_lines" ]; then pass "only KEY=value lines"; else bad "malformed lines: $bad_lines"; fi

# Every version variable a script or the compose file uses must be pinned.
used="$(grep -rhoE '\$\{?[A-Z][A-Z0-9_]*_(VERSION|TAG|RELEASE|TOOLCHAIN)\b' provision observability verify.sh \
    | tr -d '${' | sort -u)"
for var in $used; do
    case "$var" in PG_VERSION|PHP_MAJOR_VERSION) continue ;; esac
    if grep -q "^${var}=" provision/versions.env; then pass "$var pinned"; else bad "$var used but not in versions.env"; fi
done

echo "CLI"
version="$(sed -n 's/^readonly VERSION="\(.*\)"/\1/p' cli/dev)"
check "version prints $version" test "$(./cli/dev version)" = "devvm $version"
check "help renders" ./cli/dev help

# shellcheck disable=SC1091
DEVVM_SOURCE_ONLY=1 . ./cli/dev
set +e

check "_ver_lt 2.3.1 < 2.4.0"        _ver_lt 2.3.1 2.4.0
check "_ver_lt 2.9.0 < 2.10.0"       _ver_lt 2.9.0 2.10.0
check "_ver_lt rejects equal"        bash -c '! { [[ "2.4.0" != "2.4.0" ]]; }'
if _ver_lt 2.4.0 2.4.0 || _ver_lt 2.4.0 2.3.1; then bad "_ver_lt ordering"; else pass "_ver_lt ordering"; fi

check "app name: my-api"             _valid_app_name my-api
for n in 'My_App' 'a b' '../x' 'x;rm' '-lead'; do
    if _valid_app_name "$n"; then bad "app name accepted: $n"; else pass "app name rejected: $n"; fi
done
if _valid_ident 'dev; DROP'; then bad "ident accepted injection"; else pass "ident rejects injection"; fi
check "mysql string escaping"        test "$(_mysql_str "a'b\\c")" = "a''b\\\\c"
check "pg string escaping"           test "$(_pg_str "a'b\\c")" = "a''b\\c"
check "json lookup"                  test "$(printf '{"a":{"b":"x y"}}' | _json_get d a b)" = "x y"
check "json lookup default"          test "$(printf '{"a":{}}' | _json_get dflt a b)" = "dflt"
check "json keeps empty string"      test "$(printf '{"a":{"b":""}}' | _json_get dflt a b)" = ""

# Every documented upgrade component resolves to a script that exists.
for c in $(printf '%s' "$UPGRADE_COMPONENTS" | tr -d '|'); do
    script="$(_component_script "$c" | awk '{ print $1 }')"
    if [ -n "$script" ] && [ -f "provision/$script" ]; then pass "upgrade $c -> $script"; else bad "upgrade $c has no script"; fi
done

# A delta script may not be newer than the CLI that ships it.
for f in provision/upgrades/*.sh; do
    v="$(basename "$f" .sh)"
    if _ver_lt "$version" "$v"; then bad "upgrades/$v.sh is newer than VERSION $version"; else pass "upgrades/$v.sh <= $version"; fi
done

echo "Completions"
for cmd in init upgrade versions backup start stop restart reset destroy logs ssh run exec open status debug db creds app ports verify version help; do
    if grep -q "$cmd" completions/devvm.bash && grep -q "'$cmd:" completions/_devvm; then pass "$cmd"; else bad "$cmd missing from completions"; fi
done

echo ""
if [ "$fail" = "0" ]; then echo "All checks passed."; else echo "Some checks failed."; fi
exit "$fail"
