/*
 * dot: x . y = sum over i of x[i] * y[i],  vectors of length n (n >= 1).
 *
 * The main loop is unrolled into 16 independent accumulators.  This keeps many
 * loads in flight and gives the compiler several independent reduction chains
 * that can be vectorised and executed with several FMA units in parallel,
 * without requiring -ffast-math or any SIMD intrinsics/inline assembly.
 */

double dot(long n, const double *x, const double *y)
{
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;
    double s8 = 0.0, s9 = 0.0, s10 = 0.0, s11 = 0.0;
    double s12 = 0.0, s13 = 0.0, s14 = 0.0, s15 = 0.0;

    long i = 0;
    const long n16 = n & ~15L;          /* largest multiple of 16 that is <= n */

    for (; i < n16; i += 16) {
        s0  += x[i +  0] * y[i +  0];
        s1  += x[i +  1] * y[i +  1];
        s2  += x[i +  2] * y[i +  2];
        s3  += x[i +  3] * y[i +  3];
        s4  += x[i +  4] * y[i +  4];
        s5  += x[i +  5] * y[i +  5];
        s6  += x[i +  6] * y[i +  6];
        s7  += x[i +  7] * y[i +  7];
        s8  += x[i +  8] * y[i +  8];
        s9  += x[i +  9] * y[i +  9];
        s10 += x[i + 10] * y[i + 10];
        s11 += x[i + 11] * y[i + 11];
        s12 += x[i + 12] * y[i + 12];
        s13 += x[i + 13] * y[i + 13];
        s14 += x[i + 14] * y[i + 14];
        s15 += x[i + 15] * y[i + 15];
    }

    const long n4 = n & ~3L;            /* next multiple of 4 that is <= n */
    for (; i < n4; i += 4) {
        s0 += x[i + 0] * y[i + 0];
        s1 += x[i + 1] * y[i + 1];
        s2 += x[i + 2] * y[i + 2];
        s3 += x[i + 3] * y[i + 3];
    }

    for (; i < n; ++i) {                /* at most three leftovers */
        s0 += x[i] * y[i];
    }

    /* tree-shaped combination of the partial sums */
    s0  = (s0  + s1)  + (s2  + s3);
    s4  = (s4  + s5)  + (s6  + s7);
    s8  = (s8  + s9)  + (s10 + s11);
    s12 = (s12 + s13) + (s14 + s15);

    return ((s0 + s4) + (s8 + s12));
}
