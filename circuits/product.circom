pragma circom 2.0.0;

// Public factors and a public product. Declaring the inputs public makes
// nPublic four, which is the point: the multiplier vector has one public
// signal, so it cannot exercise the verifier's multi-input IC combination.
template PublicProduct() {
    signal input a;
    signal input b;
    signal input c;
    signal output d;

    signal ab;
    ab <== a * b;
    d <== ab * c;
}

component main {public [a, b, c]} = PublicProduct();
