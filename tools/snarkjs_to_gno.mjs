#!/usr/bin/env node
// Convert snarkjs output into the byte layouts the Gno groth16 package consumes.
//
// The one translation that is easy to get wrong is G2 field order. snarkjs
// prints an Fp2 element as [c0, c1] with c1 the coefficient of i. EIP-197, and
// therefore the precompile and this package, wants the imaginary part first:
// x_imag|x_real|y_imag|y_real. --selftest pins that swap against the G2
// generator the chain's own bn254 tests use, so a regression here fails loudly
// instead of producing a verifier that rejects every valid proof.
//
// Usage:
//   node tools/snarkjs_to_gno.mjs --selftest
//   node tools/snarkjs_to_gno.mjs --vk vk.json --proof proof.json --public public.json
//   node tools/snarkjs_to_gno.mjs ... --out consts.gno
//
// Exit status is non-zero on any validation failure.

import { readFileSync, writeFileSync } from "node:fs";

const CHUNK = 32;
const BYTE_CHARS = 64;

const G2_GENERATOR_SNARKJS = [
  [
    "0x1800deef121f1e76426a00665e5c4479674322d4f75edadd46debd5cd992f6ed",
    "0x198e9393920d483a7260bfb731fb5d25f1aa493335a9e71297e485b7aef312c2",
  ],
  [
    "0x12c85ea5db8c6deb4aab71808dcb408fe3d1e7690c43d37b4ce6cc0166fa7daa",
    "0x090689d0585ff075ec9e99ad690c3395bc4b313370b38ef355acdadcd122975b",
  ],
];

// EIP-197 order for the same generator, as used by gno's bn254_test.gno.
const G2_GENERATOR_EIP197 =
  "198e9393920d483a7260bfb731fb5d25f1aa493335a9e71297e485b7aef312c2" +
  "1800deef121f1e76426a00665e5c4479674322d4f75edadd46debd5cd992f6ed" +
  "090689d0585ff075ec9e99ad690c3395bc4b313370b38ef355acdadcd122975b" +
  "12c85ea5db8c6deb4aab71808dcb408fe3d1e7690c43d37b4ce6cc0166fa7daa";

const G1_GENERATOR_SNARKJS = ["0x01", "0x02", "0x01"];
const G1_GENERATOR_EIP197 =
  "0000000000000000000000000000000000000000000000000000000000000001" +
  "0000000000000000000000000000000000000000000000000000000000000002";

// snarkjs mixes bases: verification keys and proofs use 0x-prefixed hex, while
// public.json holds decimal strings. Treating a decimal string as hex silently
// changes the public input, so the base is decided explicitly and anything
// ambiguous is rejected.
function toBigInt(value) {
  if (typeof value === "bigint") return value;
  if (typeof value === "number") {
    if (!Number.isSafeInteger(value)) {
      throw new Error(`field element ${value} is not a safe integer, expected a string`);
    }
    return BigInt(value);
  }
  const text = String(value).trim();
  if (text.startsWith("0x") || text.startsWith("0X")) return BigInt(text);
  if (/^[0-9]+$/.test(text)) return BigInt(text);
  throw new Error(`cannot read field element ${text}`);
}

function fieldElement(value) {
  const bytes = toBigInt(value).toString(16);
  if (bytes.length > BYTE_CHARS) {
    throw new Error(`field element does not fit 32 bytes: ${bytes}`);
  }
  return bytes.padStart(BYTE_CHARS, "0");
}

// snarkjs G1 is [x, y, z]; z is always 1 for affine output.
function encodeG1(point, label) {
  if (!Array.isArray(point) || point.length < 2) {
    throw new Error(`${label}: expected a G1 point, got ${JSON.stringify(point)}`);
  }
  return fieldElement(point[0]) + fieldElement(point[1]);
}

// snarkjs G2 is [[x_c0, x_c1], [y_c0, y_c1], [z_c0, z_c1]].
function encodeG2(point, label) {
  if (!Array.isArray(point) || point.length < 2) {
    throw new Error(`${label}: expected a G2 point, got ${JSON.stringify(point)}`);
  }
  const [x, y] = point;
  if (!Array.isArray(x) || x.length < 2 || !Array.isArray(y) || y.length < 2) {
    throw new Error(`${label}: expected 2 coefficients per coordinate`);
  }
  return fieldElement(x[1]) + fieldElement(x[0]) + fieldElement(y[1]) + fieldElement(y[0]);
}

function gnoConst(name, hex) {
  const chunks = [];
  for (let i = 0; i < hex.length; i += BYTE_CHARS) chunks.push(hex.slice(i, i + BYTE_CHARS));
  const lines = [`\t${name} = "${chunks[0]}"`];
  for (const chunk of chunks.slice(1)) {
    lines[lines.length - 1] += " +";
    lines.push(`\t\t"${chunk}"`);
  }
  return lines.join("\n");
}

function selftest() {
  const g2 = encodeG2(G2_GENERATOR_SNARKJS, "g2 generator");
  if (g2 !== G2_GENERATOR_EIP197) {
    throw new Error(
      `G2 field order selftest failed:\n got  ${g2}\n want ${G2_GENERATOR_EIP197}`,
    );
  }
  const g1 = encodeG1(G1_GENERATOR_SNARKJS, "g1 generator");
  if (g1 !== G1_GENERATOR_EIP197) {
    throw new Error(`G1 encoding selftest failed:\n got  ${g1}\n want ${G1_GENERATOR_EIP197}`);
  }
  // Regression for reading decimal public signals as hex: 999 must encode as
  // 0x3e7, not 0x999.
  const decimal = fieldElement("999");
  const hex = fieldElement("0x3e7");
  if (decimal !== hex || !decimal.endsWith("3e7")) {
    throw new Error(`field element base selftest failed: decimal ${decimal} hex ${hex}`);
  }
  console.log("selftest ok: G1, G2 and field element bases match expectations");
}

function convert({ vk, proof, publicSignals }) {
  if (vk.protocol && vk.protocol !== "groth16") {
    throw new Error(`expected protocol groth16, got ${vk.protocol}`);
  }
  if (vk.curve && vk.curve !== "bn128" && vk.curve !== "bn254") {
    throw new Error(`expected curve bn128 or bn254, got ${vk.curve}`);
  }
  if (!Array.isArray(vk.IC) || vk.IC.length < 1) {
    throw new Error("verification key has no IC array");
  }
  const nPublic = vk.nPublic === undefined ? publicSignals.length : Number(vk.nPublic);
  if (nPublic !== publicSignals.length) {
    throw new Error(`nPublic is ${nPublic} but ${publicSignals.length} public signals were given`);
  }
  if (vk.IC.length !== nPublic + 1) {
    throw new Error(`IC has ${vk.IC.length} points, expected nPublic+1 = ${nPublic + 1}`);
  }

  const out = {
    alpha: encodeG1(vk.vk_alpha_1, "vk_alpha_1"),
    beta: encodeG2(vk.vk_beta_2, "vk_beta_2"),
    gamma: encodeG2(vk.vk_gamma_2, "vk_gamma_2"),
    delta: encodeG2(vk.vk_delta_2, "vk_delta_2"),
    ic: vk.IC.map((point, i) => encodeG1(point, `IC[${i}]`)),
    proofA: encodeG1(proof.pi_a, "pi_a"),
    proofB: encodeG2(proof.pi_b, "pi_b"),
    proofC: encodeG1(proof.pi_c, "pi_c"),
    inputs: publicSignals.map((value, i) => fieldElement(value)),
  };

  const consts = [
    gnoConst("vkAlpha", out.alpha),
    gnoConst("vkBeta", out.beta),
    gnoConst("vkGamma", out.gamma),
    gnoConst("vkDelta", out.delta),
    ...out.ic.map((point, i) => gnoConst(`vkIC${i}`, point)),
    gnoConst("proofA", out.proofA),
    gnoConst("proofB", out.proofB),
    gnoConst("proofC", out.proofC),
    ...out.inputs.map((value, i) => gnoConst(`publicInput${i}`, value)),
  ];

  const summary = [
    `nPublic ${nPublic}`,
    `IC points ${out.ic.length}`,
    `proof A ${out.proofA.length / 2} bytes`,
    `proof B ${out.proofB.length / 2} bytes`,
    `proof C ${out.proofC.length / 2} bytes`,
  ].join(", ");

  return { consts: consts.join("\n"), summary, nPublic, icCount: out.ic.length };
}

// renderTestFile wraps converted constants in a Gno test. The test is the
// artifact a reviewer can run: it either accepts the circom proof or it does
// not, with no off-chain step in between.
// Two vectors can live in one package, so generated names are prefixed. Renaming
// happens on the rendered text rather than in the template so there is one place
// that owns the mapping.
function applyNamePrefix(text, prefix) {
  const capitalised = prefix.charAt(0).toUpperCase() + prefix.slice(1);
  return text
    .replace(/\brealG1\b/g, `${prefix}G1`)
    .replace(/\brealG2\b/g, `${prefix}G2`)
    .replace(/\brealScalar\b/g, `${prefix}Scalar`)
    .replace(/\brealKey\b/g, `${prefix}Key`)
    .replace(/\brealProof\b/g, `${prefix}Proof`)
    .replace(/\brealInputs\b/g, `${prefix}Inputs`)
    .replace(/\bvkAlpha\b/g, `${prefix}Alpha`)
    .replace(/\bvkBeta\b/g, `${prefix}Beta`)
    .replace(/\bvkGamma\b/g, `${prefix}Gamma`)
    .replace(/\bvkDelta\b/g, `${prefix}Delta`)
    .replace(/\bvkIC(\d+)\b/g, `${prefix}IC$1`)
    .replace(/\bproofA\b/g, `${prefix}ProofA`)
    .replace(/\bproofB\b/g, `${prefix}ProofB`)
    .replace(/\bproofC\b/g, `${prefix}ProofC`)
    .replace(/\bpublicInput(\d+)\b/g, `${prefix}Input$1`)
    .replace(/TestRealProof/g, `Test${capitalised}Proof`);
}

function renderTestFile(result, meta) {
  const icEntries = [];
  for (let i = 0; i < result.icCount; i += 1) icEntries.push(`realG1(t, vkIC${i})`);
  const inputEntries = [];
  for (let i = 0; i < result.nPublic; i += 1) inputEntries.push(`realScalar(t, publicInput${i})`);

  const wrongInputTest =
    result.nPublic === 0
      ? ""
      : `
// TestRealProofRejectsWrongInput pins that the public signals are bound to the
// proof: a different input must change vk_x and fail.
func TestRealProofRejectsWrongInput(t *testing.T) {
	inputs := realInputs(t)
	inputs[0][scalarSize-1]++
	if err := Verify(realKey(t), realProof(t), inputs); err != ErrInvalidProof {
		t.Fatalf("want ErrInvalidProof, got %v", err)
	}
}
`;

  return `// Code generated by tools/snarkjs_to_gno.mjs. DO NOT EDIT.
//
// A real Groth16 proof produced by snarkjs from ${meta.circuit}, converted to
// the precompile byte layouts. The synthetic vectors pin the equation; this
// file pins the converter against actual circom output.
//
// circuit: ${meta.circuit}
// public signals: ${result.nPublic}
package groth16

import (
	"encoding/hex"
	"testing"
)

const (
${result.consts}
)

func realG1(t *testing.T, s string) G1 {
	t.Helper()
	var out G1
	raw, err := hex.DecodeString(s)
	if err != nil || len(raw) != g1Size {
		t.Fatalf("bad G1 constant: %v", err)
	}
	copy(out[:], raw)
	return out
}

func realG2(t *testing.T, s string) G2 {
	t.Helper()
	var out G2
	raw, err := hex.DecodeString(s)
	if err != nil || len(raw) != g2Size {
		t.Fatalf("bad G2 constant: %v", err)
	}
	copy(out[:], raw)
	return out
}

func realScalar(t *testing.T, s string) Scalar {
	t.Helper()
	var out Scalar
	raw, err := hex.DecodeString(s)
	if err != nil || len(raw) != scalarSize {
		t.Fatalf("bad scalar constant: %v", err)
	}
	copy(out[:], raw)
	return out
}

func realKey(t *testing.T) VerifyingKey {
	t.Helper()
	return VerifyingKey{
		Alpha: realG1(t, vkAlpha),
		Beta:  realG2(t, vkBeta),
		Gamma: realG2(t, vkGamma),
		Delta: realG2(t, vkDelta),
		IC:    []G1{${icEntries.join(", ")}},
	}
}

func realProof(t *testing.T) Proof {
	t.Helper()
	return Proof{
		A: realG1(t, proofA),
		B: realG2(t, proofB),
		C: realG1(t, proofC),
	}
}

func realInputs(t *testing.T) []Scalar {
	t.Helper()
	return []Scalar{${inputEntries.join(", ")}}
}

// TestRealProofVerifies is the end-to-end check: a proof produced by snarkjs
// from real circom output must be accepted on chain.
func TestRealProofVerifies(t *testing.T) {
	if err := Verify(realKey(t), realProof(t), realInputs(t)); err != nil {
		t.Fatalf("circom proof rejected on chain: %v", err)
	}
}
${wrongInputTest}`;
}

function readJson(path) {
  try {
    return JSON.parse(readFileSync(path, "utf8"));
  } catch (error) {
    throw new Error(`cannot read ${path}: ${error.message}`);
  }
}

function parseArgs(argv) {
  const args = { selftest: false };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--selftest") {
      args.selftest = true;
      continue;
    }
    if (!arg.startsWith("--")) throw new Error(`unexpected argument ${arg}`);
    const key = arg.slice(2);
    const value = argv[i + 1];
    if (value === undefined) throw new Error(`${arg} needs a value`);
    args[key] = value;
    i += 1;
  }
  return args;
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.selftest) {
    selftest();
    return;
  }
  if (!args.vk || !args.proof || !args.public) {
    throw new Error("need --vk, --proof and --public (or --selftest)");
  }
  const result = convert({
    vk: readJson(args.vk),
    proof: readJson(args.proof),
    publicSignals: readJson(args.public),
  });
  if (args["test-out"]) {
    const path = args["test-out"];
    const prefix = args.prefix || "real";
    const meta = { circuit: args.circuit || "circuits/multiplier.circom" };
    writeFileSync(path, applyNamePrefix(renderTestFile(result, meta), prefix));
    console.log(`wrote ${path}: ${result.summary}`);
    return;
  }
  if (args.out) {
    writeFileSync(args.out, result.consts + "\n");
    console.log(`wrote ${args.out}: ${result.summary}`);
    return;
  }
  console.log(result.consts);
  console.error(result.summary);
}

try {
  main();
} catch (error) {
  console.error(`error: ${error.message}`);
  process.exit(1);
}
