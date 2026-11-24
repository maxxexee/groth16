# Real proof pipeline

This directory produces one real Groth16 proof so the verifier is tested against
circom and snarkjs output, not only synthetic scalars.

`multiplier.circom` is the smallest circuit that still has a constraint system
and a public signal. Its proof value is not the point; the pipeline is.

## Commands

```bash
npm install                       # snarkjs
circom multiplier.circom --r1cs --wasm -o build

# Powers of tau. 2^10 is far more than this circuit needs, and generating it
# locally avoids trusting a downloaded ceremony file for a test vector.
snarkjs powersoftau new bn128 10 build/pot10_0000.ptau
snarkjs powersoftau contribute build/pot10_0000.ptau build/pot10_0001.ptau \
  --name="local-dev" -e="local dev entropy, not for production"
snarkjs powersoftau prepare phase2 build/pot10_0001.ptau build/pot10_final.ptau

snarkjs groth16 setup build/multiplier.r1cs build/pot10_final.ptau build/multiplier_0000.zkey
snarkjs zkey contribute build/multiplier_0000.zkey build/multiplier_final.zkey \
  --name="local-dev" -e="second local entropy, not for production"
snarkjs zkey export verificationkey build/multiplier_final.zkey build/vk.json

snarkjs groth16 fullprove input.json build/multiplier_js/multiplier.wasm \
  build/multiplier_final.zkey build/proof.json build/public.json
snarkjs groth16 verify build/vk.json build/public.json build/proof.json
```

`groth16 verify` printing `OK!` is the off-chain reference. The on-chain check is
the generated test:

```bash
node ../tools/snarkjs_to_gno.mjs \
  --vk build/vk.json --proof build/proof.json --public build/public.json \
  --test-out ../gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0/real_vector_test.gno
cd ../gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0 && gno test .
```

## Second circuit: four public signals

`product.circom` declares its three inputs public, so `nPublic` is four and the
verifier's multi-input IC combination is exercised by real snarkjs output. It
reuses the powers-of-tau file from above.

```bash
circom product.circom --r1cs --wasm -o build
snarkjs groth16 setup build/product.r1cs build/pot10_final.ptau build/product_0000.zkey
snarkjs zkey contribute build/product_0000.zkey build/product_final.zkey \
  --name="local-dev" -e="third local entropy, not for production"
snarkjs zkey export verificationkey build/product_final.zkey build/product_vk.json
snarkjs groth16 fullprove input_product.json build/product_js/product.wasm \
  build/product_final.zkey build/product_proof.json build/product_public.json
snarkjs groth16 verify build/product_vk.json build/product_public.json build/product_proof.json

node ../tools/snarkjs_to_gno.mjs \
  --vk build/product_vk.json --proof build/product_proof.json \
  --public build/product_public.json --prefix product \
  --circuit circuits/product.circom \
  --test-out ../gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0/real_product_test.gno
```

`--prefix` renames the generated identifiers so several vectors can share one
package. Public signals for this circuit are `["42", "2", "3", "7"]`: snarkjs
lists the output first, then the public inputs in declaration order.

## Trust

The ceremony here is a single local contribution, so whoever has
`build/multiplier_final.zkey` can forge proofs for this circuit. That is fine for
a test vector and is exactly the reason the README tells consumers to publish
their setup and pin the verifying key.
