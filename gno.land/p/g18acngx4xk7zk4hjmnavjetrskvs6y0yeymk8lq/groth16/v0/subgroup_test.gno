package groth16

import "testing"

// productProofBShifted is productProofB plus a point T of order dividing the G2
// cofactor, so it is on the twist but outside the order-r subgroup. T is [r]P
// for a point P found by solving y^2 = x^3 + b2 over Fp2, and it was added with
// gnark-crypto; see tools/g2cofactor, which regenerates this constant.
const productProofBShifted = "0086cc967d056ce1a9a5002640e4b9b029b5165528da7b7ac429105299132e3e" +
	"2f2f668e9449f571a68b2800d08780850b592e379cd7da0b6c5e2e0b888a9a0e" +
	"2a64b6eb6109ba85002cd2ae21e2fe5f92a64128da14aadd69f1a0750b388b0f" +
	"24e78f4bbaacae686de16920a91094e7662bdc76945e807402ed64c85dae667f"

// TestProofWithCofactorComponentInBIsRejected pins what happens to a proof whose
// B carries a component outside the order-r subgroup.
//
// The rejection happens in the precompile's parser, not in the pairing. The
// stdlib's parseG2 (gnovm/stdlibs/crypto/bn254/bn254.go) rejects a point that is
// on the twist but not in the order-r subgroup, PairingCheck then answers nil,
// and this package reports the short answer as ErrInvalidProof.
//
// Gno cannot ask the membership question directly: crypto/bn254 exposes G1Add,
// G1Mul and PairingCheck only, with no G2 arithmetic and no membership test. So
// this is the stdlib's check, not this package's, and the test is what notices if
// a future stdlib drops it. The test cannot tell the two possible mechanisms
// apart, because a point the parser accepts and the pairing rejects also ends in
// ErrInvalidProof; it pins the outcome, which is what callers depend on.
func TestProofWithCofactorComponentInBIsRejected(t *testing.T) {
	proof := productProof(t)
	if proof.B == productG2(t, productProofBShifted) {
		t.Fatal("shifted constant equals the real proof element")
	}
	proof.B = productG2(t, productProofBShifted)
	if err := Verify(productKey(t), proof, productInputs(t)); err != ErrInvalidProof {
		t.Fatalf("proof with non-subgroup B: got %v, want ErrInvalidProof", err)
	}
}
