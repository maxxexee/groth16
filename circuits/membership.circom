pragma circom 2.1.6;

include "../node_modules/circomlib/circuits/poseidon.circom";

// Proves three things at once without revealing which member is proving:
//
//   1. Poseidon(secret) equals one of the published commitments.
//   2. Poseidon(secret, proposalId) equals the published nullifier.
//   3. The public choice is a single bit.
//
// The member list is passed in full as public inputs. That is O(n) in gas and
// fine for the small groups this is built for (a committee, a guild, a grant
// panel); a Merkle root is the shape to move to when the list grows, and it
// changes this file only, not the verifier or the realm's proof handling.
//
// The nullifier is derived from proposalId, so one secret yields a different
// nullifier per proposal: a member votes once per proposal, and two votes on the
// same proposal cannot both hide behind different nullifiers.
template Membership(n) {
    signal input commitments[n];
    signal input proposalId;
    signal input nullifier;
    signal input choice;

    signal input secret;
    signal input selector[n];

    // One-hot selector: exactly one slot is 1, the rest are 0.
    signal selectorSum[n + 1];
    selectorSum[0] <== 0;
    for (var i = 0; i < n; i++) {
        selector[i] * (selector[i] - 1) === 0;
        selectorSum[i + 1] <== selectorSum[i] + selector[i];
    }
    selectorSum[n] === 1;

    // The chosen commitment must equal the hash of the proving secret.
    component commitmentHash = Poseidon(1);
    commitmentHash.inputs[0] <== secret;

    signal mismatch[n + 1];
    mismatch[0] <== 0;
    for (var i = 0; i < n; i++) {
        mismatch[i + 1] <== mismatch[i] + selector[i] * (commitmentHash.out - commitments[i]);
    }
    mismatch[n] === 0;

    // The nullifier must be the hash of the secret and this proposal.
    component nullifierHash = Poseidon(2);
    nullifierHash.inputs[0] <== secret;
    nullifierHash.inputs[1] <== proposalId;
    nullifierHash.out === nullifier;

    choice * (choice - 1) === 0;
}

component main {public [commitments, proposalId, nullifier, choice]} = Membership(8);
