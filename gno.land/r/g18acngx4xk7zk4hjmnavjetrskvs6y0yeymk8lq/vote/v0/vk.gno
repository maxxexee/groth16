package vote

import "gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0"

// Generated from circuits/build/membership_vk.json by tools/snarkjs_to_gno.mjs.
// The key belongs to circuits/membership.circom: eight member commitments,
// then the proposal id, the receipt and the choice. Do not edit by hand.
const (
	vkAlpha = "282a8e8dcb40021ae948c217f363fbfd4760da2324d049d673e32a5ea11307e8" +
		"0610de429a01cdff4210bf39a088b985ad2efc154587e1691c89d8a431566ef3"
	vkBeta = "138d09a1deede41a1ffac8bd8cd38ace75868f8bae6bd28bcc614a38d54fd992" +
		"2587ffc57f47b3da1107ba3ed8be7bf97cae44f04f23f2fadb49c4a989ebe8d6" +
		"2bfef9e8323f9d9414da504b7a80fc9b39fb3910193cc8a07b23e436cf89c0c8" +
		"0d9c9f5799e121c1857a5610d54dea0174961a800aaa1c0103a02b657fcaa08b"
	vkGamma = "198e9393920d483a7260bfb731fb5d25f1aa493335a9e71297e485b7aef312c2" +
		"1800deef121f1e76426a00665e5c4479674322d4f75edadd46debd5cd992f6ed" +
		"090689d0585ff075ec9e99ad690c3395bc4b313370b38ef355acdadcd122975b" +
		"12c85ea5db8c6deb4aab71808dcb408fe3d1e7690c43d37b4ce6cc0166fa7daa"
	vkDelta = "0147eff1e884bce04ab05467a6607f62e0fda407e75b0f9d5b0ec011f57eb46d" +
		"03e92168a07f5989a6a38a2d4beb5e10c33fa8dc8bbcc5ebdd6b6a69e4c73088" +
		"030c9464426c952584340cf30b5eaa3ce11ba1b3a8a85eba7679d4dc2bddcdbc" +
		"1ba2d8e091a469ec7d6163b05edd4f4e88de23b8002159eef73b54b0983d2ff9"
	vkIC0 = "2c5604f379ae6f0425f60bcb07bbfdcb0f0f4f0bcb228b6957c8d054f691f315" +
		"0b33f7442c399da0b6518be92055bb6b8b0291c039674e36461abb4ce9dad0d9"
	vkIC1 = "2c46f22f311be60d40944db01489f8f3cdd4de39c607c07badcb423d2f19a052" +
		"2f1f78f119b9c3af934ee0290d3d3dde2d61f29b4f105a643756c98f97877924"
	vkIC2 = "0fadc01d367daad411b372d818ffc0d9c5718b8f5326d04663fdd15bc37bde12" +
		"0ca110e173626fa3fac0395ffec3e631abc2aa2a28d9d20e88040baadf07d779"
	vkIC3 = "0f34c1e9ce8698f5192b4b91193de37424caced40d8b5d705e70885d604fbdb6" +
		"2dec1d9a592ca0b0742b5bc1df53f6cf8fdea91964992642ca6a514ed75a560d"
	vkIC4 = "15672312158f2adbee5bb53facd729fd9e0224531566c61f603587ab4ed16e34" +
		"0507e67001444972469c3569231807ba3c2ae865d43462764ada85bea843f5da"
	vkIC5 = "25b1f9b715c94dc59c69ab83d3f747bb154780d645a5a136b6d1496241ed7210" +
		"28ea715d180536b27c544cbcbd934a491740d2674e114ad42a0ec4f2013dc863"
	vkIC6 = "1f7a1a27c85f0c1831f0bb5882c4811442dd5c07c5bc41ee8b2ca78dc285e04c" +
		"3004c00fed54a8d29a67723cc2bf79944881027e24c58f30070396d9d5fa8731"
	vkIC7 = "2e5876ed4296a0c4b3cff9fa38a08a6446bf8d24fe7542e2b174643167ce3d02" +
		"087f68d7edf3ed0deaad266f9afb19082d947988ed92bf7ee7961c4491ecf279"
	vkIC8 = "0c4e91b8c70772cd11ca410089173c90409793dd7e909ee5d3a7de7686e57ae5" +
		"0a31c403b705a88293359b00c407c5fad6ada8f8d0e2ebd44d4f71ed30fc73c3"
	vkIC9 = "29e4351803c1c90c696e62cc6b1c1d48a65578053c0709744d81e1ae2066d06c" +
		"2b36662b7b0d711d71944b19632becb073713b8a04ee6fc1649125e41e783a97"
	vkIC10 = "2c9c6ab8a344db71c1cac78d964244eba8f354f502fe2b490302f5e7837d6b84" +
		"107706444ab013a80fcf396db51455bfff22717e9cfd40d53416b4a8940f4b8e"
	vkIC11 = "1adcd97483924038f23e8f1448b458c287eb4acd41eb212f9602ae83adf4c649" +
		"19a2cb3c84c1ec17673d03fbf7ec652a5d18b29ba4b4af77c31ba16c7eff2796"
)

// verifyingKey is the only key this realm accepts proofs against, so a caller
// cannot substitute a key of their own.
var verifyingKey = groth16.VerifyingKey{
	Alpha: mustG1(vkAlpha, "vkAlpha"),
	Beta:  mustG2(vkBeta, "vkBeta"),
	Gamma: mustG2(vkGamma, "vkGamma"),
	Delta: mustG2(vkDelta, "vkDelta"),
	IC: []groth16.G1{
		mustG1(vkIC0, "vkIC0"), mustG1(vkIC1, "vkIC1"), mustG1(vkIC2, "vkIC2"), mustG1(vkIC3, "vkIC3"), mustG1(vkIC4, "vkIC4"), mustG1(vkIC5, "vkIC5"), mustG1(vkIC6, "vkIC6"), mustG1(vkIC7, "vkIC7"), mustG1(vkIC8, "vkIC8"), mustG1(vkIC9, "vkIC9"), mustG1(vkIC10, "vkIC10"), mustG1(vkIC11, "vkIC11"),
	},
}
