// MsgRun script: verifies a real Groth16 proof against the deployed verifier.
//
// The vector below comes from circuits/multiplier.circom (a * b = 33 with
// a = 3, b = 11), generated with snarkjs and converted by tools/snarkjs_to_gno.mjs.
// The input word is the public signal, 0x21 = 33.
//
// scripts/localnet.sh rewrites the import path to the package it just deployed,
// so this file stays valid against the repo path for anyone running it by hand.
//
// Run it with:
//
//	gnokey maketx run -gas-fee 60000000ugnot -gas-wanted 60000000 \
//	  -broadcast --chainid dev -remote http://127.0.0.1:26657 demo scripts/verify_onchain.gno
package main

import (
	"encoding/hex"

	"gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0"
)

const (
	a = "0473fb1536769d5b4d864032b6bcf000ddcfc83742c21bb3ab3d8c915a282a78" +
		"15d327ab9c038142956e0cb31e0d02846bc04910f9fe0d0dd1367f7ab71fcc01"
	b = "1a1f6546b80184fcf8e7fe602a3b31db97562c295db223ad3693ec57ae98d604" +
		"19f162bfed9340d2f12c41356ed1689a6f7da0e671a0749eb0dcf4ece0ff0f0d" +
		"0d157c27cbdab569ed416445fd79253a3255c02529ac3ab849ed856b12945d9b" +
		"0229efe5db270acfc697ef2e1bd24c6a840222bb9774c13e943fb4b814b0a4db"
	c = "1d8269487bff682539d66b8c400545f809315589f64830b044a635155bb92a09" +
		"07178f8a79b20895c601a9efb3a0b98128672c1cb9af4da37a71e0f9497bea3b"

	alpha = "282a8e8dcb40021ae948c217f363fbfd4760da2324d049d673e32a5ea11307e8" +
		"0610de429a01cdff4210bf39a088b985ad2efc154587e1691c89d8a431566ef3"
	beta = "138d09a1deede41a1ffac8bd8cd38ace75868f8bae6bd28bcc614a38d54fd992" +
		"2587ffc57f47b3da1107ba3ed8be7bf97cae44f04f23f2fadb49c4a989ebe8d6" +
		"2bfef9e8323f9d9414da504b7a80fc9b39fb3910193cc8a07b23e436cf89c0c8" +
		"0d9c9f5799e121c1857a5610d54dea0174961a800aaa1c0103a02b657fcaa08b"
	gamma = "198e9393920d483a7260bfb731fb5d25f1aa493335a9e71297e485b7aef312c2" +
		"1800deef121f1e76426a00665e5c4479674322d4f75edadd46debd5cd992f6ed" +
		"090689d0585ff075ec9e99ad690c3395bc4b313370b38ef355acdadcd122975b" +
		"12c85ea5db8c6deb4aab71808dcb408fe3d1e7690c43d37b4ce6cc0166fa7daa"
	delta = "0124a1bdfa335929a63e25e3b9edd24aa5a2e77e3cb8707340ea8875b3bc1a39" +
		"0dd358595d76b3e455860a9c4942315e80b232d7b4426fc9384a81cbe53d56da" +
		"0769a423fc9f677fc41dd7f05e2a38379961294cf39df1befa089b32284b07ab" +
		"2cd8fb64465fbfcb4e98fc8929262e62bd032a5209e5be6c30126db00b9d63ec"

	ic0 = "0b1d6b6a38c79763e7abd35f17709df6907f5d8993a1d09c95cb7c09788aab5a" +
		"2ebdbdf2ac3804f6561d27d4a5157bafcea76f6ea24549b4b846e3dabf795b89"
	ic1 = "1e7b360cf657d1f078ba4b88b8e18fac16308ccf27675f0c2f5531a4a8a0cf61" +
		"0e5960116be1d953a47cf4bf92aa60c3b68ed61c2a6c80414d15438cadad5025"

	in0 = "0000000000000000000000000000000000000000000000000000000000000021"
)

func g1(s string) groth16.G1 {
	raw, err := hex.DecodeString(s)
	if err != nil {
		panic(err)
	}
	var out groth16.G1
	copy(out[:], raw)
	return out
}

func g2(s string) groth16.G2 {
	raw, err := hex.DecodeString(s)
	if err != nil {
		panic(err)
	}
	var out groth16.G2
	copy(out[:], raw)
	return out
}

func scalar(s string) groth16.Scalar {
	raw, err := hex.DecodeString(s)
	if err != nil {
		panic(err)
	}
	var out groth16.Scalar
	copy(out[:], raw)
	return out
}

func main() {
	key := groth16.VerifyingKey{
		Alpha: g1(alpha),
		Beta:  g2(beta),
		Gamma: g2(gamma),
		Delta: g2(delta),
		IC:    []groth16.G1{g1(ic0), g1(ic1)},
	}
	proof := groth16.Proof{A: g1(a), B: g2(b), C: g1(c)}
	inputs := []groth16.Scalar{scalar(in0)}

	if err := groth16.Verify(key, proof, inputs); err != nil {
		panic(err)
	}
	println("groth16: proof verified on chain for input 0x21")
}
