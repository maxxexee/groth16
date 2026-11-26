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
// This package has no explicit subgroup check because it cannot: crypto/bn254
// exposes G1Add, G1Mul and PairingCheck only, with no G2 arithmetic and no
// membership test. The shifted B passes everything the package does check
// (length, non-zero, and the precompile's own on-curve parsing), so the
// rejection below comes from the pairing check itself. The pairing is bilinear
// on r-torsion inputs, and on an input outside the subgroup its final
// exponentiation lands on a value other than one, so the equation fails.
//
// That makes subgroup rejection a property of the precompile rather than a
// guarantee of this package, which is why the behaviour is pinned here: if a
// future stdlib change made PairingCheck ignore non-subgroup components, this
// test fails instead of the verifier silently accepting non-canonical proofs.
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
