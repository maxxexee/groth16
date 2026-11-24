pragma circom 2.0.0;

// Smallest circuit that still produces a real constraint system and a public
// signal. It is not a demo; it exists so the verifier is exercised against
// actual circom and snarkjs output instead of synthetic scalars.
template Multiplier() {
    signal input a;
    signal input b;
    signal output c;

    c <== a * b;
}

component main = Multiplier();
