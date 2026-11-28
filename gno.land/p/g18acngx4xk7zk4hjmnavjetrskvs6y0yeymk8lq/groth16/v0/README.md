# groth16

Groth16 proof verification for Gno.land, in Gno, on top of `crypto/bn254`.

This package turns a snarkjs-compatible Groth16 verifying key and proof into a
single `Verify` call that any realm or script can make. The verification equation
is the standard pairing check

    e(A, B) = e(alpha, beta) * e(sum(IC[i] * input[i]), gamma) * e(C, delta)

evaluated with one `bn254.PairingCheck` and one `bn254.G1ScalarMul` per public
input. No trusted setup is performed here and no proving code is included: the
package only decides whether a proof is valid.

## Usage

```gno
import "gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0"

key := groth16.VerifyingKey{
	Alpha: alpha,
	Beta:  beta,
	Gamma: gamma,
	Delta: delta,
	IC:    []groth16.G1{ic0, ic1},
}
proof := groth16.Proof{A: a, B: b, C: c}
inputs := []groth16.Scalar{publicSignal}

if err := groth16.Verify(key, proof, inputs); err != nil {
	// proof rejected
}
```

`G1` is 64 bytes uncompressed, `G2` is 128 bytes, `Scalar` is 32 bytes big-endian.
The converter in `tools/snarkjs_to_gno.mjs` turns snarkjs output into these
constants, and `circuits/` holds two circuits to regenerate vectors with.

## Errors

`Verify` returns `ErrMalformedProof`, `ErrMalformedKey`, `ErrPublicInputs`,
`ErrInputRange` or `ErrInvalidProof`. A malformed `Alpha` or `IC` point, a
malformed `A`, a wrong public input count, or an input greater than or equal to
the group order is rejected before any pairing runs. An off-curve `B`, `C`,
`Beta`, `Gamma` or `Delta` is only visible to the pairing and comes back as
`ErrInvalidProof`.

## Subgroup validation

`crypto/bn254` exposes `G1Add`, `G1Mul` and `PairingCheck`, with no G2 arithmetic
and no membership test, so this package cannot check that proof elements are in
the order-r subgroup before using them. The precompile does it while parsing:
`parseG2` in `gnovm/stdlibs/crypto/bn254/bn254.go` rejects a point that is on the
twist but not in the order-r subgroup, and `PairingCheck` then answers nil, which
this package reports as `ErrInvalidProof`.

That is the stdlib's check, not this package's, so
`TestProofWithCofactorComponentInBIsRejected` pins the outcome: it feeds a proof
whose `B` carries a point of order dividing the G2 cofactor and expects
`ErrInvalidProof`. The test cannot tell the two possible mechanisms apart, a
parse-time rejection or a pairing that misses one, because both end in the same
error. It fails if a future stdlib stops rejecting the point and the equation
somehow still holds. `tools/g2cofactor` regenerates the constant in that test
from the real proof vector.

Two consequences for anyone building on this:

- Do not key an "already used" set on proof bytes. Groth16 proofs are randomised,
  so the same statement has many valid encodings.
- Key it on the public inputs instead. Those are safe as keys because
  `ErrInputRange` rejects the non-reduced encodings, leaving one byte string per
  value. For a voting realm that key is the nullifier.

## Cost

Measured on a local chain: a `MsgRun` that builds this key and proof and calls
`Verify` uses about 23.3M gas, nearly all of it in the pairing check. Deploying
the source (12,649 bytes over three files) uses about 18.7M gas plus 2,476,600
ugnot of storage fee for 24,766 bytes stored. Figures move by a few hundred gas
between runs.

## Tests

    gno test -v .

The test vectors are real: `circuits/*.circom` were compiled with circom, proven
with snarkjs, and the resulting keys and proofs converted to the constants in
the `*_test.gno` files. Tests cover valid proofs, tampered proofs, dropped
inputs, off-curve points, unreduced inputs and the order boundary.
