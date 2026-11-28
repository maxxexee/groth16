# groth16 for Gno

A Groth16 zkSNARK verifier for Gno.land, written in Gno on top of the chain's
`crypto/bn254` precompiles. One pure package, no trusted verifier service, no
off-chain oracle.

Any realm can import it and check that a proof is valid for a verifying key and
a set of public inputs. The circuit stays on chain next to the code that trusts
it.

## What has been run

Everything in this table was executed in this repository. Commands are in
`circuits/README.md`.

| Check | Command | Result |
|---|---|---|
| Package tests | `gno test .` in the package directory | 16 tests pass, exit 0 |
| Real circom proof, on chain | `TestRealProofVerifies` | passes; circuit `multiplier.circom`, public signal `33` |
| Real 4-signal circuit, on chain | `TestProductProofVerifies` | passes; circuit `product.circom`, public signals `42, 2, 3, 7` |
| Real proof, wrong input | `TestRealProofRejectsWrongInput` | `ErrInvalidProof` |
| Synthetic valid proof, 2 inputs | `TestVectorVerifies` | passes through four pairings with a 2-input MSM |
| Wrong public input | `TestVectorRejectsWrongInput` | `ErrInvalidProof` |
| Tampered `B` (valid point) | `TestVectorRejectsTamperedProof` | `ErrInvalidProof` |
| Dropped input | `TestVectorRejectsDroppedInput` | `ErrPublicInputs` |
| Degenerate key | `TestVerifyRejectsDegenerateKey` | `ErrMalformedKey` |
| Infinity in proof | `TestVerifyRejectsInfinityInProof` | `ErrMalformedProof` |
| Off-curve key point | `TestVerifyRejectsOffCurveKeyPoint` | `ErrMalformedKey` |
| G2 byte layout | `TestG2GeneratorEncodingIsAccepted` | precompiles accept the constant |
| Converter layouts | `node tools/snarkjs_to_gno.mjs --selftest` | G1, G2 and field bases match |

Toolchain used: circom 2.2.3 compiled from source, snarkjs 0.7.6, Gno built from
`gnolang/gno` master.

## Measured cost

From `gno test -v`, which includes the test harness and the key and proof
validation probes, so treat both as upper bounds:

| Proof | Public inputs | Gas |
|---|---|---|
| Real circom proof | 1 | 16,139,110 |
| Synthetic vector | 2 | 17,719,944 |
| Real circom proof | 4 | 20,915,515 |

Two pairing factors cost 4,630,081 in `TestPairingProductOfInverseIsOne`, so a
bare four-pair check is roughly 9 to 10M. The remainder is one G1 multiplication
per public input plus validation.

At 1 ugnot per 1000 gas, a verification costs about 0.016 GNOT at one public
input and 0.021 GNOT at four. Each extra public input adds roughly 1.6M.

## Prior art and attribution

There is already a Groth16 verifier in the Gno tree:
`gnovm/stdlibs/crypto/cometblszk`. It is a pure-Gno port of Union's CometBLS
verifier (`evm/contracts/lib/CometblsZKVerifier.sol`), sourced from
`onbloc/gno-ibc/stdlibs/crypto` and merged into `gnolang/gno` by moul in PR
#5725 on 2026-05-28, co-authored by Lee ByeongJun. It is fixed to Union's
circuit: hard-coded key, fixed input shape, not importable for another circuit.
It is prior art for the same idea on this chain and worth reading for the
CometBLS case.

The equation and the byte layouts here are taken from the Groth16 paper and
EIP-196/EIP-197, not from that file. A four-factor product with a negated `A`,
G2 in `x_imag|x_real|y_imag|y_real` order, and a check that the pairing result
is exactly `0...01` are what the standard and the precompile require, so any
correct verifier looks the same at that level. Nothing here is copied from
`cometblszk`; where the two resemble each other is where the spec and the
precompile leave no choice.

What this package adds is the surface: an arbitrary verifying key, key and proof
validation including the infinity rejection, a variable-length IC vector, and
the converter and vectors shipped alongside.

The Gno monorepo is GPL, copyright NewTendermint LLC (`LICENSE.md`). This
package is MIT licensed, see `LICENSE`, and carries no code from it.

## Trust model, stated plainly

- **The verifying key is the trust anchor.** Whoever ran the circuit-specific
  trusted setup can forge proofs for that circuit. On Gno the key has to be
  pinned in the consuming realm's state or source, and the setup contributors
  and ceremony have to be published.
- **The verifier proves the statement, not the inputs.** A valid proof says the
  private inputs satisfy the circuit. It says nothing about whether those inputs
  were true in the world.
- **Replay and double-use are the realm's job.** `Verify` is stateless. A
  nullifier set, a used-proof set or a nonce belongs in the importing realm. This
  package will happily verify the same proof twice.
- **Malleability.** The precompiles reduce scalars modulo the group order, so two
  encodings of the same public input verify identically. Do not treat accepted
  input bytes as canonical, and do not use them as a map key without normalising.
- **Infinity is rejected on purpose.** With every key term at infinity the
  pairing product equals one and a zero proof would pass, so a degenerate key is
  refused before pairing.

## Remaining gaps

- No consumer realm yet. The package is submitted to `onyx-1` and parked under
  the `inert` policy, waiting for an approver.
- The converter is validated against two real circuits (one and four public
  signals) and one synthetic vector. Nothing here has a nontrivial constraint
  system yet: both circuits are multiplications, so a hash circuit (Poseidon or
  SHA-256) is the next shape to cover.
- The local ceremony is a single contribution, so the test vector's proving key
  is not a secret from its author. That is acceptable for a vector and is called
  out in `circuits/README.md`.
- Verification gas is now measured on chain, not in the harness: a `MsgRun` that
  verifies the product circuit used 23.3M gas. That is affordable for
  low-frequency checks such as one vote per member and expensive for anything
  per-transaction, which is a limit worth stating rather than hiding.
- Subgroup rejection is the stdlib's, not this package's: `parseG2` in
  `gnovm/stdlibs/crypto/bn254/bn254.go` refuses a G2 point outside the order-r
  subgroup before the pairing runs, and Gno has no callable membership test. A
  test pins the observed behaviour and `tools/g2cofactor` regenerates its input;
  see the package README.

## License

MIT. See `LICENSE`.

## Layout

```
gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/
  groth16/v0/                the package, hand-written tests, generated vectors
circuits/                    multiplier.circom, product.circom, inputs, pipeline
tools/gen_vectors.py         synthetic valid vectors, self-checking
tools/snarkjs_to_gno.mjs     snarkjs JSON to Gno constants or a generated test
tools/g2cofactor/            Go helper: builds the non-subgroup point the test uses
scripts/localnet.sh          one command: local chain, deploy, verify, links
scripts/verify_onchain.gno   the MsgRun runner that script sends
```

## Usage

```go
import "gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0"

// vk and proof are built from pinned constants. real_vector_test.gno and
// vectors_test.gno are the reference for the shapes.
if err := groth16.Verify(vk, proof, inputs); err != nil {
    panic("invalid proof")
}
```

`Verify` returns `ErrPublicInputs`, `ErrMalformedKey`, `ErrMalformedProof` or
`ErrInvalidProof`. The distinction matters for user-facing messages: a malformed
proof is a caller bug, an invalid proof is a rejected claim.

## Running it

The Gno toolchain is not vendored here. Build it once:

```bash
git clone --depth 1 https://github.com/gnolang/gno.git
cd gno && go build -o ~/bin/gno ./gnovm/cmd/gno
export GNOROOT="$PWD"
```

Then:

```bash
cd gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0
gno test -v .

.venv/bin/python tools/gen_vectors.py          # regenerate vectors_test.gno
node tools/snarkjs_to_gno.mjs --selftest       # pin the byte layouts
```

The real proof pipeline (circom, powers of tau, snarkjs, conversion) is written
out in `circuits/README.md`. Its last step regenerates
`gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0/real_vector_test.gno`.

### Run it on a local chain

`scripts/localnet.sh` does the whole thing in one command: it starts a local Gno
node from a fresh genesis, deploys the package with a transaction, then calls it
from a `MsgRun` script with a real snarkjs proof and public input. Both
transactions print their hash, height and gas. The node runs with the default
submission policy, so no approver sits in the path.

```bash
scripts/localnet.sh          # run, open the page, serve until Ctrl-C
KEEP=0 scripts/localnet.sh   # run, print results, exit
```

The deploy key lives in `~/.gno-localnet` and is created once, so the package
lands at the same path and the same URL on every run. Each transaction prints an
RPC URL that returns it as JSON (`/tx?hash=0x…`), with `"Error": null` on
success and its gas. The chain is fresh each time, so heights and hashes change
between runs even though the path does not.

It needs `gnodev` and `gnokey` from the same checkout as `gno`:

```bash
go build -o ~/gno-build/bin/gnodev  ./contribs/gnodev
go build -o ~/gno-build/bin/gnokey  ./gno.land/cmd/gnokey
```

A run reads roughly: deploy 18.7M gas and 24,766 bytes stored, verify 23.3M gas
returning `groth16: proof verified on chain for input 0x21`. The node keeps its
state in memory, so stopping it discards that history.

## Deploying to Onyx

Gno.land has no username namespaces yet, only address-derived ones, so the
deployer's `g1` address is part of the path. This package is built for
`gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0` on `onyx-1`,
and `gnomod.toml` carries the same string. Nothing in the code depends on it:
moving namespaces is one line there plus the directory name.

```bash
# Only the source ships. The test vectors stay in the repo: nothing on chain
# reads them and they are most of the per-byte deploy cost.
mkdir -p /tmp/groth16-lean
cp gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0/gnomod.toml \
   gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0/groth16.gno \
   /tmp/groth16-lean/

gnokey maketx addpkg \
  -pkgpath gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0 \
  -pkgdir /tmp/groth16-lean \
  -gas-fee 20000ugnot -gas-wanted 20000000 \
  -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 \
  -simulate only supernova
```

Drop `-simulate only` to broadcast. The simulation prints the exact storage fee
and a suggested gas figure; use those.

### Submitted, not yet callable

`addpkg` landed on 2026-11-25 at height 1,388,502. This is the second submission
on the path: the first, at height 1,388,296, uploaded the whole directory, and
was replaced so the parked bytes are the source only.

| Field | Value |
|---|---|
| tx | `rU24nG0SahaevEE8KMs6WmU9LSlIUSBTYxQc6h6lcY0=` |
| source bytes | 9,466 (`gnomod.toml` and `groth16.gno`) |
| gas used | 15,122,259 |
| gas fee | 15,880 ugnot |
| storage deposit | none yet, about 0.95 GNOT when enabled |
| status | `inert`, waiting for an approver |

`onyx-1` runs `vm:p:code_submission_policy = "inert"`. Under that policy
`addpkg` stores the source without typechecking it, without executing it and
without taking the storage deposit. One of the chain's seven `pkg_approvers`
has to send `enablepkg` before the package is callable, and it was still parked
when this was written: at height 1,414,549 the package is `"pending":true` with
reason `waiting for a package approver to enable it`, in a queue of 178 paths
from 58 addresses, 121 of them realms. `vm/qinertpaths` on the public RPC lists
them.

Until then `vm/qdoc`, `vm/qfile` and `vm/qrender` all answer `package not found`
for the path, because the source has not been compiled into the store.

Check the state with:

```bash
gnokey query vm/qpkgmeta_json \
  -data gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0 \
  -remote https://rpc.onyx.testnets.gno.land:443
```

`"status":"live"` means enabled, `"inert"` means still parked, `"absent"`
means nothing landed.

Preprocess is charged at 1,250 gas per source byte, so source size is most of a
deploy's cost: the whole directory at 29,868 bytes used 40,620,460 gas, and the
source alone at 9,466 bytes used 15,122,259. That is a 63% cut for bytes no
caller reads. The storage deposit scales the same way at 100 ugnot per byte,
roughly 0.95 GNOT against 2.99 GNOT.
