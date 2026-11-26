#!/usr/bin/env bash
# Runs the verifier on a throwaway local Gno chain, end to end:
#
#   1. start a local node from a fresh genesis (no approver, default policy)
#   2. deploy the groth16 package with a transaction
#   3. call it from a MsgRun script with a real snarkjs proof and public input
#
# Both transactions print their hash, block height, gas and the RPC URL that
# shows the transaction. The deploy key is kept in $KEYHOME between runs, so the
# package path and the explorer URL are the same every time:
#
#   http://127.0.0.1:8888/p/<KEY_ADDR>/groth16/v0
#
# The chain itself is fresh each run and lives only while the node runs, which
# is why the history changes: same address, same path, new heights and hashes.
#
# Requirements: gnodev and gnokey on PATH, or BIN=/dir/with/binaries.
#   gnodev: go build ./contribs/gnodev
#   gnokey: go build ./gno.land/cmd/gnokey
#
# Usage:
#   scripts/localnet.sh          # run, open the page, serve until Ctrl-C
#   KEEP=0 scripts/localnet.sh   # run, print results, exit
set -euo pipefail

GNOROOT=${GNOROOT:-$HOME/gno-build/gno}
BIN=${BIN:-$HOME/gno-build/bin}
KEEP=${KEEP:-1}
VOTE=${VOTE:-1}
KEYHOME=${KEYHOME:-$HOME/.gno-localnet}
export PATH="$BIN:$PATH"
export GNOROOT

REPO=$(cd "$(dirname "$0")/.." && pwd)
SRC_PATH=gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0
SRC_DIR=$REPO/$SRC_PATH
REALM_SRC_PATH=gno.land/r/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/vote/v0
REALM_SRC_DIR=$REPO/$REALM_SRC_PATH
FIXTURE=$REPO/circuits/demo_vote.json
RPC=http://127.0.0.1:26657
WEB=http://127.0.0.1:8888

for cmd in gnodev gnokey curl; do
	command -v "$cmd" >/dev/null || { echo "$cmd not found; set BIN=/path/to/bin" >&2; exit 1; }
done

# A node left running from an earlier attempt would own the ports and answer
# with its own (different) package path, so refuse instead of guessing.
if command -v lsof >/dev/null; then
	for port in 26657 8888; do
		if lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then
			echo "port $port is already in use — stop the other node first (pkill -f 'gnodev local')" >&2
			exit 1
		fi
	done
fi

# One key, created once and reused, so the deployed path is stable.
mkdir -p "$KEYHOME"
if [[ ! -d $KEYHOME/data ]]; then
	printf '%s\n\n' "$(gnokey generate)" |
		gnokey add --recover -home "$KEYHOME" -insecure-password-stdin demo >/dev/null 2>&1
fi
ADDR=$(gnokey list -home "$KEYHOME" | sed -n 's/.*addr: \(g1[a-z0-9]*\).*/\1/p' | head -1)
[[ -n $ADDR ]] || { echo "could not create a local key in $KEYHOME" >&2; exit 1; }
PKG_PATH=gno.land/p/$ADDR/groth16/v0
URL=$WEB/p/$ADDR/groth16/v0
echo "key:   $ADDR  ($KEYHOME)"
echo "path:  $PKG_PATH"

TMP=$(mktemp -d)
NODE_PID=
cleanup() {
	[[ -n $NODE_PID ]] && kill "$NODE_PID" 2>/dev/null || true
	rm -rf "$TMP"
}
trap cleanup EXIT

# An empty workspace: nothing is preloaded, so the package below arrives through
# a real transaction rather than through the dev loader.
mkdir -p "$TMP/node"
: >"$TMP/node/gnowork.toml"
(
	cd "$TMP/node" &&
		exec gnodev local . -add-account "$ADDR=10000000000ugnot" >"$TMP/gnodev.log" 2>&1
) &
NODE_PID=$!

printf 'starting chain'
for _ in $(seq 1 60); do
	if curl -s --max-time 2 "$RPC/status" | grep -q latest_block_height; then
		echo " ready"
		break
	fi
	printf '.'
	sleep 1
done
curl -s --max-time 2 "$RPC/status" | grep -q latest_block_height ||
	{ echo "chain did not start:" >&2; cat "$TMP/gnodev.log" >&2; exit 1; }

# Staged source only: gnomod.toml, the package and its README. Test files are
# not part of a deployment and only add storage fee.
STAGE=$TMP/stage/groth16/v0
mkdir -p "$STAGE"
cp "$SRC_DIR/groth16.gno" "$SRC_DIR/README.md" "$STAGE/"
sed "s|^module = .*|module = \"$PKG_PATH\"|" "$SRC_DIR/gnomod.toml" >"$STAGE/gnomod.toml"

field() { sed -n "s/^$1: *//p" <<<"$2" | head -1; }

# gnokey prints hashes base64; the RPC wants hex.
tx_url() {
	local hex
	hex=$(printf '%s' "$1" | base64 -d 2>/dev/null | od -An -tx1 | tr -d ' \n')
	echo "$RPC/tx?hash=0x$hex"
}

echo
echo "== deploy: $PKG_PATH"
DEPLOY=$(
	printf '\n' | gnokey maketx addpkg -home "$KEYHOME" \
		-pkgpath "$PKG_PATH" -pkgdir "$STAGE" \
		-gas-fee 10000000ugnot -gas-wanted 80000000 \
		-broadcast --chainid dev -remote "$RPC" \
		-insecure-password-stdin demo 2>&1
) || { echo "$DEPLOY" >&2; exit 1; }
[[ -n $(field 'TX HASH' "$DEPLOY") ]] || { echo "$DEPLOY" >&2; exit 1; }
echo "   height $(field HEIGHT "$DEPLOY")  tx $(field 'TX HASH' "$DEPLOY")"
echo "   gas $(field 'GAS USED' "$DEPLOY")  stored $(field 'STORAGE DELTA' "$DEPLOY")  storage fee $(field 'STORAGE FEE' "$DEPLOY")"
echo "   see it: $(tx_url "$(field 'TX HASH' "$DEPLOY")")"

echo
echo "== verify: real proof from circuits/multiplier.circom"
sed "s|$SRC_PATH|$PKG_PATH|g" "$REPO/scripts/verify_onchain.gno" >"$TMP/verify_onchain.gno"
RUN=$(
	printf '\n' | gnokey maketx run -home "$KEYHOME" \
		-gas-fee 2000000ugnot -gas-wanted 60000000 \
		-broadcast --chainid dev -remote "$RPC" \
		-insecure-password-stdin demo "$TMP/verify_onchain.gno" 2>&1
) || { echo "$RUN" >&2; exit 1; }
grep -q "proof verified on chain" <<<"$RUN" || { echo "$RUN" >&2; exit 1; }
echo "   height $(field HEIGHT "$RUN")  tx $(field 'TX HASH' "$RUN")"
echo "   gas $(field 'GAS USED' "$RUN")"
echo "   output: $(grep -o 'groth16: proof verified on chain.*' <<<"$RUN" | head -1)"
echo "   see it: $(tx_url "$(field 'TX HASH' "$RUN")")"

if [[ $VOTE == 1 && -d $REALM_SRC_DIR ]]; then
	REALM_PATH=gno.land/r/$ADDR/vote/v0
	# gnoweb addresses realms as /r/<addr>/..., without the gno.land prefix.
	REALM_URL=$WEB/$REALM_PATH
	REALM_URL=${REALM_URL#*/r/gno.land/}
	REALM_URL=$WEB/r/${REALM_URL#*/r/}
	REALM_URL=${REALM_URL%/}
	[[ -f $FIXTURE ]] || { echo "missing $FIXTURE" >&2; exit 1; }

	# The realm and the package are staged under the demo key's namespace, so
	# their import paths and the realm's own path are rewritten for this run.
	RSTAGE=$TMP/stage/vote/v0
	mkdir -p "$RSTAGE"
	for f in vote.gno vk.gno; do
		sed -e "s|$SRC_PATH|$PKG_PATH|g" -e "s|$REALM_SRC_PATH|$REALM_PATH|g" \
			"$REALM_SRC_DIR/$f" >"$RSTAGE/$f"
	done
	sed "s|^module = .*|module = \"$REALM_PATH\"|" "$REALM_SRC_DIR/gnomod.toml" >"$RSTAGE/gnomod.toml"

	echo
	echo "== deploy realm: $REALM_PATH"
	RDEPLOY=$(
		printf '\n' | gnokey maketx addpkg -home "$KEYHOME" \
			-pkgpath "$REALM_PATH" -pkgdir "$RSTAGE" \
			-gas-fee 10000000ugnot -gas-wanted 80000000 \
			-broadcast --chainid dev -remote "$RPC" \
			-insecure-password-stdin demo 2>&1
	) || { echo "$RDEPLOY" >&2; exit 1; }
	[[ -n $(field 'TX HASH' "$RDEPLOY") ]] || { echo "$RDEPLOY" >&2; exit 1; }
	echo "   height $(field HEIGHT "$RDEPLOY")  tx $(field 'TX HASH' "$RDEPLOY")"
	echo "   gas $(field 'GAS USED' "$RDEPLOY")"

	# One transaction per member commitment, exactly as a real registration would.
	echo
	printf 'registering members'
	for commitment in $(python3 -c "import json;print(' '.join(json.load(open('$FIXTURE'))['commitments']))"); do
		REG=$(
			printf '\n' | gnokey maketx call -home "$KEYHOME" \
				-pkgpath "$REALM_PATH" -func Register -args "$commitment" \
				-gas-fee 1000000ugnot -gas-wanted 5000000 \
				-broadcast --chainid dev -remote "$RPC" \
				-insecure-password-stdin demo 2>&1
		) || { echo; echo "$REG" >&2; exit 1; }
		printf '.'
	done
	echo " done"

	PA=$(python3 -c "import json;print(json.load(open('$FIXTURE'))['proofA'])")
	PB=$(python3 -c "import json;print(json.load(open('$FIXTURE'))['proofB'])")
	PC=$(python3 -c "import json;print(json.load(open('$FIXTURE'))['proofC'])")
	RECEIPT=$(python3 -c "import json;print(json.load(open('$FIXTURE'))['receipt'])")

	vote() {
		printf '\n' | gnokey maketx call -home "$KEYHOME" \
			-pkgpath "$REALM_PATH" -func Vote \
			-args "$PA" -args "$PB" -args "$PC" -args "$RECEIPT" -args "1" \
			-gas-fee 4000000ugnot -gas-wanted 80000000 \
			-broadcast --chainid dev -remote "$RPC" \
			-insecure-password-stdin demo 2>&1
	}

	echo
	echo "== vote: member 3 of 8, choice yes, with a real proof"
	FIRST=$(vote) || true
	[[ -n $(field 'TX HASH' "$FIRST") ]] || { echo "$FIRST" >&2; exit 1; }
	echo "   height $(field HEIGHT "$FIRST")  tx $(field 'TX HASH' "$FIRST")"
	echo "   gas $(field 'GAS USED' "$FIRST")"
	echo "   see it: $(tx_url "$(field 'TX HASH' "$FIRST")")"

	echo
	echo "== vote again with the same receipt: must be refused"
	SECOND=$(vote) || true
	if grep -q "already voted" <<<"$SECOND"; then
		echo "   refused: $(grep -o 'this member already voted on this poll' <<<"$SECOND" | head -1)"
	else
		echo "   UNEXPECTED: the second vote was not refused" >&2
		echo "$SECOND" >&2
		exit 1
	fi

	echo
	echo "== the page, as a visitor sees it"
	gnokey query vm/qrender -remote "$RPC" --data "$REALM_PATH:" 2>&1 | sed -n '/^data:/,$p' | sed '$d' | sed 's/^data: //'
	echo "realm page:   $REALM_URL"
fi

echo
echo "package page: $URL"
echo "node log:     $TMP/gnodev.log"

if [[ $KEEP == 1 ]]; then
	echo
	echo "chain live at $RPC, explorer at $WEB — Ctrl-C to stop (state is in memory)"
	command -v open >/dev/null && open "$URL" 2>/dev/null || true
	wait $NODE_PID
fi
