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
// asking anyone, and it closes for good at the first vote: the member list is
// part of the public input vector, so a later registration would change it under
// proofs that are already built. A production deployment would also gate who
// may register in the first place.
package vote

import (
	"chain/runtime"
	"encoding/hex"
	"strconv"
	"strings"

	"gno.land/p/g18acngx4xk7zk4hjmnavjetrskvs6y0yeymk8lq/groth16/v0"
)

const (
	// roundTitle is what the page leads with.
	roundTitle = "Community grants, round 1"
	// askGnot is what each application asks for. Both ask for the whole pool, so
	// a round is a choice between them rather than a split.
	askGnot = 5000
	// The shortlist. The circuit's choice is a single bit, so a round is a
	// decision between two applications, and option i is choice i. The two
	// projects are illustrative: the names and asks stand in for real
	// applications, and nothing else in the realm refers to them.
	projectAName = "Atlas"
	projectBName = "Beacon"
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

var (
	// The question and the asks quote askGnot instead of repeating the number, so
	// the page, State and the rendered realm page cannot disagree about it.
	roundQuestion = "Which project gets this round's " + gnot(askGnot) + "?"
	projectAAsk   = gnot(askGnot) + " — a public map of the market district's food stalls"
	projectBAsk   = gnot(askGnot) + " — a free wifi mesh for the market square"
)

// gnot renders an amount with thousands separators, so an ask reads the same in
// the page, in State and on the rendered realm page.
func gnot(n int) string {
	digits := strconv.Itoa(n)
	if len(digits) > 3 {
		digits = digits[:len(digits)-3] + "," + digits[len(digits)-3:]
	}
	return digits + " GNOT"
}

// The demo proof. Member slot demoMember voted no. The secret, the receipt and
// the proof are all published, because a visitor needs a command that runs
// rather than a placeholder. Nothing here belongs in a real election: anyone
// who reads this page can spend that one receipt.
const (
	demoMember  = 5
	demoProofA  = "0e049c01947ed3a2b9201af90304fbb41e68802f73445437e985311f971661a2" +
		"172174f21c5ce8088dce200f68820386ac0ca30f843d25bec68ea53c76472075"
	demoProofB  = "281c1720eacd7626afd3bb2ccde0e7a4611ed3f3606985b4615cbb41c17ff7b7" +
		"1cf5c9db09f95db8a61baa18edd46a0c8bfce8f4b7f872859b964217835f097f" +
		"0f399e5b6bdcd3244405c9c01576f4312afb0b6ce4b06a0502956e08a28f6cb7" +
		"0c55ed8c52916d7e1492f44247b89384700a7ca5368d5d6852f29c919683c1c4"
	demoProofC  = "0cbadc9afc18f3ef3e9d378fa29210daf259d99a450fb0b621fc24f4652347a2" +
		"00daf1c4779dda741951d976c8e600a4de119cecb89a49dfc3bf4f1567e7aeb5"
	demoReceipt = "1ea3995fbfa410b37f070e7ebe8fedf0891d4672c7565ffda3c8d2154abad9ee"
)

// demoRemote, demoChainID and demoKeyHome describe the local chain that
// scripts/localnet.sh starts. Deploying this realm elsewhere changes these three
// lines and nothing else on the page.
const (
	demoRemote  = "http://127.0.0.1:26657"
	demoChainID = "dev"
	demoKeyHome = "~/.gno-localnet"
)

// receipt is one spent nullifier and the choice that came with it.
type receipt struct {
	prefix string
	choice int
}

var (
	// members holds registered commitments in registration order. The order is
	// part of the public input vector, so Register refuses to change it once a
	// vote exists.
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
	if len(receipts) > 0 {
		panic("the member list is frozen once a vote exists")
	}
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
	// Crossing for the same reason as Register. Nothing about the caller is
	// stored, so no receipt can be tied to an address in this realm's state. The
	// transaction that carries the vote still shows its sender, and the page says
	// so rather than promising more than this layer delivers.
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

// State is the machine-readable snapshot the vote page reads over RPC. Gno has
// no JSON library in this build, so the format is flat key=value pairs separated
// by semicolons, with the spent receipts as a comma-separated list. Everything
// here is already public on the rendered page; this is the same data in a shape
// a browser can parse without scraping markdown.
func State() string {
	var b strings.Builder
	b.WriteString("members=" + strconv.Itoa(len(members)))
	b.WriteString(";atlas=" + strconv.Itoa(tally[0]))
	b.WriteString(";beacon=" + strconv.Itoa(tally[1]))
	b.WriteString(";max=" + strconv.Itoa(maxMembers))
	b.WriteString(";ask=" + strconv.Itoa(askGnot))
	// The headline and the two asks: what the round is about and what each
	// application wants. Neither contains a semicolon, so the flat format holds.
	b.WriteString(";question=" + roundQuestion)
	b.WriteString(";askA=" + projectAAsk)
	b.WriteString(";askB=" + projectBAsk)
	// The member commitments, shortened the same way receipts are. They are
	// public inputs to the circuit, so they are public here too; a commitment
	// says nothing about who holds the matching secret.
	b.WriteString(";commitments=")
	for i, m := range members {
		if i > 0 {
			b.WriteString(",")
		}
		b.WriteString(memberPrefix(m))
	}
	// Each entry is prefix:choice, so the page can show which project a receipt
	// paid for without the chain ever holding a name next to it.
	b.WriteString(";spent=")
	for i, r := range receipts {
		if i > 0 {
			b.WriteString(",")
		}
		b.WriteString(r.prefix + ":" + strconv.Itoa(r.choice))
	}
	return b.String()
}

// memberPrefix renders a commitment the same way a receipt is rendered: long
// enough to tell two apart, short enough to sit in a table.
func memberPrefix(m groth16.Scalar) string {
	s := hex.EncodeToString(m[:])
	if len(s) > receiptPrefixLength {
		return s[:receiptPrefixLength]
	}
	return s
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

// demoVoteCommand is the call that spends the demo receipt, with every argument
// filled in. The leading echo feeds gnokey an empty password, which is what the
// localnet key has; no escapes are involved, so the block survives copying.
func demoVoteCommand() string {
	return `echo "" | gnokey maketx call \` + "\n" +
		`  -pkgpath ` + realmPath + ` \` + "\n" +
		`  -func Vote \` + "\n" +
		`  -args ` + demoProofA + ` \` + "\n" +
		`  -args ` + demoProofB + ` \` + "\n" +
		`  -args ` + demoProofC + ` \` + "\n" +
		`  -args ` + demoReceipt + ` \` + "\n" +
		`  -args 0 \` + "\n" +
		`  -gas-fee 4000000ugnot -gas-wanted 80000000 \` + "\n" +
		`  -chainid ` + demoChainID + ` -remote ` + demoRemote + ` \` + "\n" +
		`  -home ` + demoKeyHome + ` -insecure-password-stdin demo` + "\n"
}

// Render is the page a visitor sees. It states the round, the shortlist and the
// tally, says what the chain actually checks, and then hands over one command
// that works, because a page that only explains is not a demo.
func Render(path string) string {
	var b strings.Builder
	b.WriteString("# " + roundTitle + "\n\n")
	b.WriteString("**" + roundQuestion + "**\n\n")
	b.WriteString("The tally is public. The realm keeps no name beside a vote.\n\n")
	b.WriteString(strconv.Itoa(len(members)) + " of " + strconv.Itoa(maxMembers) +
		" member slots filled · " + castLine(len(receipts)) + " · **OPEN**\n\n")
	b.WriteString(optionRow(0, tally[0], len(receipts)) + "\n")
	b.WriteString(optionRow(1, tally[1], len(receipts)) + "\n\n")

	b.WriteString("## The shortlist\n\n")
	b.WriteString("**" + projectAName + "** · " + projectAAsk + "\n\n")
	b.WriteString("**" + projectBName + "** · " + projectBAsk + "\n\n")
	b.WriteString("One of them gets the money. Both names are illustrative: they stand in for two applications in this round.\n\n")

	b.WriteString("## What the proof hides\n\n")
	b.WriteString("Eight members decide where this round's money goes. The chain stores them as eight numbers, called commitments, and cannot turn those numbers back into names.\n\n")
	b.WriteString("A member votes by sending a proof instead of an identity: *one of those eight picked " + projectAName + "*. The chain checks the proof itself, four elliptic-curve pairings computed inside the transaction that carries the vote, and then adds one to that project's tally. It never stores which of the eight spoke.\n\n")
	b.WriteString("That guarantee stops at the realm. A vote is a signed transaction, so the account that sent it is public. The realm records the receipt and the choice and no address beside them, and a proof is not bound to a sender, so anyone holding it can submit it. A relayer is what would hide the sender as well.\n\n")
	b.WriteString("Votes are usually hidden so that a buyer cannot check how someone voted. This demo hides the link inside the realm only: the transaction still shows its sender, so a buyer who knows the address can read the vote.\n\n")
	b.WriteString("The chain does learn that this member had not already voted, because a member's receipt is one-time. Spending it twice is refused, and that refusal is what keeps the round honest without keeping a list of who came.\n\n")
	b.WriteString("No address appears on this page. The transaction behind a vote is the one place a sender is visible.\n\n")

	b.WriteString("## Try it, in one paste\n\n")
	b.WriteString("Member slot " + strconv.Itoa(demoMember) + " has not voted. Its proof is already generated, because this is a demo and the secret is published, so the command below is complete rather than a template. It votes for " + projectAName + ". Paste it into a terminal:\n\n")
	b.WriteString("```bash\n" + demoVoteCommand() + "```\n\n")
	b.WriteString("Then reload this page: " + projectAName + " goes up by one and a new receipt appears. Run the same block a second time and the chain answers `this member already voted on this poll`.\n\n")
	b.WriteString("`gnokey` has to be on your PATH — this repo builds it into `~/gno-build/bin`. If your key is not named `demo`, change the last word. This realm is written for the local chain that `scripts/localnet.sh` starts; on another chain, change `-remote` and `-chainid` too.\n\n")

	b.WriteString("## Receipts\n\n")
	if len(receipts) == 0 {
		b.WriteString("No votes yet.\n\n")
	} else {
		b.WriteString("| receipt | project |\n|---|---|\n")
		for _, r := range receipts {
			b.WriteString("| `" + r.prefix + "…` | " + projectName(r.choice) + " |\n")
		}
		b.WriteString("\nEach row is a one-time number derived from a member's secret and this round, not a person. The realm records that the receipt was spent and what it paid for, with no address beside it.\n\n")
	}

	b.WriteString("## Where the code is\n\n")
	b.WriteString("The verifier is the package `gno.land/p/…/groth16/v0`: four pairings, plus one scalar multiplication per public input. This realm is `" + realmPath + "`, and it owns the commitments, the spent receipts and the tally. The circuit is `circuits/membership.circom` in the repository.\n")
	return b.String()
}

// projectName maps a choice to the project it funds.
func projectName(choice int) string {
	if choice == 1 {
		return projectBName
	}
	return projectAName
}

// optionRow renders one project's tally with its share of the votes cast.
func optionRow(choice, count, total int) string {
	return bar(projectName(choice), count) + "  " + share(count, total)
}

// share is a project's percentage of the votes cast so far.
func share(count, total int) string {
	if total == 0 {
		return "0%"
	}
	return strconv.Itoa(count*100/total) + "%"
}

// castLine phrases the vote count without the "1 votes" a literal plural would
// produce.
func castLine(n int) string {
	if n == 1 {
		return "1 vote cast"
	}
	return strconv.Itoa(n) + " votes cast"
}

// bar renders one tally row with a proportional block bar.
func bar(label string, count int) string {
	blocks := strings.Repeat("█", count)
	if count == 0 {
		blocks = "·"
	}
	return label + "  " + strconv.Itoa(count) + "  " + blocks
}
