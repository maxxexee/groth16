// Builds the input for circuits/membership.circom and prints the public values
// the realm needs.
//
// Members are deterministic so the demo can be repeated: each secret is a hash
// of a fixed label, standing in for a secret a member would generate and keep.
//
//   node tools/gen_membership_input.mjs [voterIndex] [choice] [proposalId]
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import { createRequire } from "node:module";

// circomlibjs lives next to the circuits, so resolve it from there.
const require = createRequire(new URL("../circuits/package.json", import.meta.url));
const { buildPoseidon } = require("circomlibjs");

const MEMBERS = 8;
const voterIndex = Number(process.argv[2] ?? 0);
const choice = Number(process.argv[3] ?? 1);
const proposalId = BigInt(process.argv[4] ?? 1);

if (voterIndex < 0 || voterIndex >= MEMBERS) {
  throw new Error(`voterIndex must be 0..${MEMBERS - 1}`);
}
if (choice !== 0 && choice !== 1) {
  throw new Error("choice must be 0 or 1");
}

const poseidon = await buildPoseidon();
const toBig = (v) => BigInt(poseidon.F.toString(v));

// One secret per member, derived from a label so runs are reproducible.
const secrets = Array.from({ length: MEMBERS }, (_, i) =>
  BigInt("0x" + createHash("sha256").update(`supernova-member-${i}`).digest("hex")),
);

const commitments = secrets.map((s) => toBig(poseidon([s])));
const nullifier = toBig(poseidon([secrets[voterIndex], proposalId]));
const selector = Array.from({ length: MEMBERS }, (_, i) => (i === voterIndex ? 1 : 0));

const input = {
  commitments: commitments.map(String),
  proposalId: String(proposalId),
  nullifier: String(nullifier),
  choice,
  secret: String(secrets[voterIndex]),
  selector,
};

const strip = (v) => v.toString(16).padStart(64, "0");
console.log(
  JSON.stringify(
    {
      commitments: commitments.map(strip),
      nullifier: strip(nullifier),
      proposalId: strip(proposalId),
      choice,
      voterIndex,
    },
    null,
    2,
  ),
);
writeFileSync(new URL("../circuits/input_membership.json", import.meta.url), JSON.stringify(input));
