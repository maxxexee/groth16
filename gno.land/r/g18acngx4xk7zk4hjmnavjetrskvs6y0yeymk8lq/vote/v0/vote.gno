// Package vote is an anonymous, non-double-votable poll over a fixed member
// list. A member proves in zero knowledge that they are one of the registered
// commitments, without revealing which one, and each member can count at most
// once per proposal.
//
// The verifier lives in gno.land/p/.../groth16/v0. This realm owns the policy:
// which commitments are members, which receipts have been spent, and what the
// tally is. Nothing here trusts an off-chain server.
//
// Registration is open in this demo so a reviewer can add a commitment without
// asking anyone. A production deployment would gate it.
package vote

import (
	"chain/runtime"
	"encoding/hex"
	"strconv"
	"strings"

	"gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0"
)

const (
	// proposalTitle is the question being voted on.
	proposalTitle = "Fund the mural from the community pool?"
	// maxMembers bounds the member list, and is fixed by the circuit, which
	// takes exactly this many commitments as public inputs.
	maxMembers = 8
	// receiptPrefixLength is how much of a receipt the page shows. Enough to
	// tell receipts apart, not enough to reconstruct anything.
	receiptPrefixLength = 16
	// realmPath is this realm's own path, printed in the instructions. It is
	// rewritten when the realm is deployed under a different key.
	realmPath = "gno.land/r/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/vote/v0"
)

// receipt is one spent nullifier and the choice that came with it.
type receipt struct {
	prefix string
	choice int
}

var (
	// members holds registered commitments in registration order. The order is
	// part of the public input vector, so it must not change after votes exist.
	members []groth16.Scalar
	// spent is keyed on the full nullifier, so a second vote with the same
	// nullifier is refused regardless of how the proof is encoded.
	spent = map[string]bool{}
	// tally counts receipts, not addresses: nothing links a count to a member.
	tally [2]int
	// receipts is the public list shown on the page.
	receipts []receipt
)

// Register adds a member commitment. The commitment is Poseidon(secret), which
// the member computes and keeps the secret for; the realm never sees the secret.
func Register(cur realm, commitmentHex string) {
	// A transaction has to reach a crossing function, and this also refuses
	// calls that did not come straight from a user. Nothing about the caller is
	// recorded: this list holds commitments, never voters.
	runtime.AssertOriginCall()
	if len(members) >= maxMembers {
		panic("this poll's member list is full")
	}
	commitment := mustScalar(commitmentHex, "commitment")
	for _, existing := range members {
		if existing == commitment {
			panic("that commitment is already registered")
		}
	}
	members = append(members, commitment)
}

// Vote records one vote. It panics when the proof is not valid for these
// members and this proposal, and when the receipt has already been spent, which
// is what stops a member from voting twice.
func Vote(cur realm, proofAHex, proofBHex, proofCHex, receiptHex string, choice int) {
	// Crossing for the same reason as Register, and here it matters more:
	// nothing about the caller is stored, so no receipt can be tied to an
	// address.
	runtime.AssertOriginCall()
	if choice != 0 && choice != 1 {
		panic("choice must be 0 for no or 1 for yes")
	}
	if len(members) == 0 {
		panic("no members registered yet")
	}
	receiptID := mustScalar(receiptHex, "receipt")
	key := string(receiptID[:])
	if spent[key] {
		panic("this member already voted on this poll")
	}

	proof := groth16.Proof{
		A: mustG1(proofAHex, "proof A"),
		B: mustG2(proofBHex, "proof B"),
		C: mustG1(proofCHex, "proof C"),
	}
	if err := groth16.Verify(verifyingKey, proof, publicInputs(receiptID, choice)); err != nil {
		panic("that proof is not valid for this poll: " + err.Error())
	}

	spent[key] = true
	tally[choice]++
	prefix := receiptHex
	if len(prefix) > receiptPrefixLength {
		prefix = prefix[:receiptPrefixLength]
	}
	receipts = append(receipts, receipt{prefix: prefix, choice: choice})
}

// publicInputs lays out the vector the circuit committed to: every member slot
// (empty slots are zero), the proposal id, the receipt, then the choice.
func publicInputs(receipt groth16.Scalar, choice int) []groth16.Scalar {
	inputs := make([]groth16.Scalar, 0, maxMembers+3)
	for i := 0; i < maxMembers; i++ {
		if i < len(members) {
			inputs = append(inputs, members[i])
			continue
		}
		inputs = append(inputs, groth16.Scalar{})
	}
	inputs = append(inputs, proposalID(), receipt, choiceScalar(choice))
	return inputs
}

// proposalID is the scalar 1: one poll per deployment, so the id is constant.
func proposalID() groth16.Scalar {
	var id groth16.Scalar
	id[len(id)-1] = 1
	return id
}

// choiceScalar encodes the choice as the field element the circuit checks.
func choiceScalar(choice int) groth16.Scalar {
	var out groth16.Scalar
	if choice == 1 {
		out[len(out)-1] = 1
	}
	return out
}

// mustScalar parses a 32-byte big-endian field element, naming the field in the
// error so a caller knows which argument was wrong.
func mustScalar(s, field string) groth16.Scalar {
	var out groth16.Scalar
	raw, err := hex.DecodeString(s)
	if err != nil || len(raw) != len(out) {
		panic("bad " + field + ": expected " + strconv.Itoa(len(out)*2) + " hex characters")
	}
	copy(out[:], raw)
	return out
}

// mustG1 parses a 64-byte G1 point in the verifier's encoding.
func mustG1(s, field string) groth16.G1 {
	var out groth16.G1
	raw, err := hex.DecodeString(s)
	if err != nil || len(raw) != len(out) {
		panic("bad " + field + ": expected " + strconv.Itoa(len(out)*2) + " hex characters")
	}
	copy(out[:], raw)
	return out
}

// mustG2 parses a 128-byte G2 point in the verifier's encoding.
func mustG2(s, field string) groth16.G2 {
	var out groth16.G2
	raw, err := hex.DecodeString(s)
	if err != nil || len(raw) != len(out) {
		panic("bad " + field + ": expected " + strconv.Itoa(len(out)*2) + " hex characters")
	}
	copy(out[:], raw)
	return out
}

// Render is the page a visitor sees. It leads with the question and the tally,
// keeps the cryptography out of the way, and shows receipts rather than voters.
func Render(path string) string {
	var b strings.Builder
	b.WriteString("# Tavern vote\n\n")
	b.WriteString("**" + proposalTitle + "**\n\n")
	b.WriteString(strconv.Itoa(len(members)) + " of " + strconv.Itoa(maxMembers) +
		" member slots filled · " + strconv.Itoa(tally[0]+tally[1]) + " vote(s) cast · **OPEN**\n\n")
	b.WriteString(bar("YES", tally[1]) + "\n")
	b.WriteString(bar("NO", tally[0]) + "\n\n")
	b.WriteString("Your address never appears on this page. Neither does anyone else's.\n\n")

	b.WriteString("## Cast your vote\n\n")
	b.WriteString("Members vote with one command, using the proof they generated offline:\n\n")
	b.WriteString("```bash\ngnokey maketx call -pkgpath " + realmPath +
		" \\\n  -func Vote -args \"<proofA>\" -args \"<proofB>\" -args \"<proofC>\" -args \"<receipt>\" -args \"1\" \\\n  -gas-fee 2000000ugnot -gas-wanted 60000000 -chainid dev -remote http://127.0.0.1:26657 <your-key>\n```\n\n")
	b.WriteString("Tried to vote twice? The chain refuses the second attempt. That refusal is the privacy working.\n\n")

	b.WriteString("## Receipts\n\n")
	if len(receipts) == 0 {
		b.WriteString("No votes yet.\n")
		return b.String()
	}
	b.WriteString("| receipt | vote |\n|---|---|\n")
	for _, r := range receipts {
		vote := "NO"
		if r.choice == 1 {
			vote = "YES"
		}
		b.WriteString("| `" + r.prefix + "…` | " + vote + " |\n")
	}
	b.WriteString("\nEach receipt is a one-time number derived from a member's secret and this poll. The chain can see that a receipt was spent; it cannot see by whom.\n")
	return b.String()
}

// bar renders one tally row with a proportional block bar.
func bar(label string, count int) string {
	blocks := strings.Repeat("█", count)
	if count == 0 {
		blocks = "·"
	}
	return label + "  " + strconv.Itoa(count) + "  " + blocks
}
