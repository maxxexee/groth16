// Command g2cofactor shifts a G2 point by a point outside the order-r subgroup.
//
// It exists to produce the constant in subgroup_test.gno: a Groth16 proof element
// that is on the BN254 twist but not in the pairing subgroup, which is how the
// verifier's behaviour for non-subgroup inputs gets pinned. MapToG2 is not usable
// for this because it clears the cofactor; instead this solves y^2 = x^3 + b2
// over Fp2 for small x, then multiplies by r to keep only the part outside the
// subgroup.
//
//	go run . <128-byte g2 hex, EIP-197 layout>
package main

import (
	"encoding/hex"
	"fmt"
	"math/big"
	"os"

	bn254 "github.com/consensys/gnark-crypto/ecc/bn254"
	"github.com/consensys/gnark-crypto/ecc/bn254/fp"
)

// rHex is the BN254 scalar field order, the order of the pairing subgroups.
const rHex = "30644e72e131a029b85045b68181585d2833e84879b9709143e1f593f0000001"

// g2Size is the uncompressed G2 encoding: x_imag | x_real | y_imag | y_real.
const g2Size = 128

// xSearchLimit bounds the search for an x whose curve equation has a square
// root. Roughly half of all x values work, so the search ends almost at once.
const xSearchLimit = 200

// fp2 is a0 + a1*u with u^2 = -1, the field the twist is defined over.
type fp2 struct {
	a0, a1 fp.Element
}

func addFp2(x, y fp2) fp2 {
	var out fp2
	out.a0.Add(&x.a0, &y.a0)
	out.a1.Add(&x.a1, &y.a1)
	return out
}

func mulFp2(x, y fp2) fp2 {
	var out fp2
	var p, q, t, u fp.Element
	p.Mul(&x.a0, &y.a0)
	q.Mul(&x.a1, &y.a1)
	out.a0.Sub(&p, &q)
	t.Mul(&x.a0, &y.a1)
	u.Mul(&x.a1, &y.a0)
	out.a1.Add(&t, &u)
	return out
}

func squareFp2(x fp2) fp2 { return mulFp2(x, x) }

// sqrtFp2 returns y with y^2 = a, reporting whether a is a square in Fp2.
// For a1 != 0, a is a square exactly when its norm a0^2 + a1^2 is a square in
// Fp, and the square root follows from the square root of that norm.
func sqrtFp2(a fp2) (fp2, bool) {
	var out fp2
	if a.a1.IsZero() {
		var root, check fp.Element
		root.Sqrt(&a.a0)
		check.Square(&root)
		if !check.Equal(&a.a0) {
			return out, false
		}
		out.a0 = root
		return out, true
	}
	var t1, t2, norm fp.Element
	t1.Square(&a.a0)
	t2.Square(&a.a1)
	norm.Add(&t1, &t2)
	if norm.Legendre() != 1 {
		return out, false
	}
	var normRoot, two, half, real fp.Element
	normRoot.Sqrt(&norm)
	two.SetUint64(2)
	half.Inverse(&two)
	real.Add(&a.a0, &normRoot)
	real.Mul(&real, &half)
	if real.Legendre() != 1 {
		real.Sub(&a.a0, &normRoot)
		real.Mul(&real, &half)
	}
	var x0, denom, inv, x1 fp.Element
	x0.Sqrt(&real)
	denom.Mul(&two, &x0)
	inv.Inverse(&denom)
	x1.Mul(&a.a1, &inv)
	out.a0 = x0
	out.a1 = x1
	check := squareFp2(out)
	if !check.a0.Equal(&a.a0) || !check.a1.Equal(&a.a1) {
		return fp2{}, false
	}
	return out, true
}

// twistB2 returns b2 = 3/(9+u), the twist's curve constant: (27 - 3u)/82.
func twistB2() fp2 {
	var eightyTwo, inv82, c27, c3 fp.Element
	eightyTwo.SetUint64(82)
	inv82.Inverse(&eightyTwo)
	c27.SetUint64(27)
	c3.SetUint64(3)
	var b2 fp2
	b2.a0.Mul(&c27, &inv82)
	b2.a1.Mul(&c3, &inv82)
	b2.a1.Neg(&b2.a1)
	return b2
}

func decodeG2(raw []byte) bn254.G2Affine {
	var p bn254.G2Affine
	p.X.A1.SetBytes(raw[0:32])
	p.X.A0.SetBytes(raw[32:64])
	p.Y.A1.SetBytes(raw[64:96])
	p.Y.A0.SetBytes(raw[96:128])
	return p
}

func encodeG2(p bn254.G2Affine) string {
	var out []byte
	for _, e := range []fp.Element{p.X.A1, p.X.A0, p.Y.A1, p.Y.A0} {
		b := e.Bytes()
		out = append(out, b[:]...)
	}
	return hex.EncodeToString(out)
}

func isInfinity(p bn254.G2Affine) bool { return p.X.IsZero() && p.Y.IsZero() }

// twistPoint returns a point on the twist outside the order-r subgroup, by
// solving the curve equation for the first x that has a square root.
func twistPoint() (bn254.G2Affine, uint64, bool) {
	b2 := twistB2()
	for n := uint64(1); n < xSearchLimit; n++ {
		var x fp2
		x.a0.SetUint64(n)
		cube := mulFp2(squareFp2(x), x)
		y, ok := sqrtFp2(addFp2(cube, b2))
		if !ok {
			continue
		}
		var p bn254.G2Affine
		p.X.A0 = x.a0
		p.X.A1 = x.a1
		p.Y.A0 = y.a0
		p.Y.A1 = y.a1
		if p.IsOnCurve() {
			return p, n, true
		}
	}
	return bn254.G2Affine{}, 0, false
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: g2cofactor <g2 hex, 128 bytes, EIP-197 layout>")
		os.Exit(1)
	}
	raw, err := hex.DecodeString(os.Args[1])
	if err != nil || len(raw) != g2Size {
		fmt.Fprintln(os.Stderr, "need 128 bytes of hex")
		os.Exit(1)
	}
	r, ok := new(big.Int).SetString(rHex, 16)
	if !ok {
		panic("bad order constant")
	}
	base := decodeG2(raw)
	fmt.Printf("input B      on-curve=%v in-subgroup=%v\n", base.IsOnCurve(), base.IsInSubGroup())

	point, at, found := twistPoint()
	if !found {
		fmt.Fprintln(os.Stderr, "no on-twist point found")
		os.Exit(1)
	}
	fmt.Printf("twist point  x.a0=%d on-curve=%v in-subgroup=%v\n", at, point.IsOnCurve(), point.IsInSubGroup())

	var cofactor bn254.G2Affine
	cofactor.ScalarMultiplication(&point, r)
	fmt.Printf("cofactor T   on-curve=%v in-subgroup=%v infinity=%v\n",
		cofactor.IsOnCurve(), cofactor.IsInSubGroup(), isInfinity(cofactor))
	if isInfinity(cofactor) {
		fmt.Fprintln(os.Stderr, "degenerate cofactor point, pick another x")
		os.Exit(1)
	}

	var shifted bn254.G2Affine
	shifted.Add(&base, &cofactor)
	fmt.Printf("B+T          on-curve=%v in-subgroup=%v infinity=%v\n",
		shifted.IsOnCurve(), shifted.IsInSubGroup(), isInfinity(shifted))
	fmt.Println(encodeG2(shifted))
}
