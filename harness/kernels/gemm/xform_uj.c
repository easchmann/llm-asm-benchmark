/* Transformed-C control for gemm, stronger variant: ref.c's i-k-j order plus 4-way unroll-and-jam of i, so that
   each loaded element of B feeds four rows of C. Same summation order per element as ref.c, bit-identical.
   No intrinsics. */
void ref_gemm(long ni, long nj, long nk, double alpha, double beta, double *restrict C, const double *restrict A,
              const double *restrict B)
{
    for (long i = 0; i < ni * nj; i++)
        C[i] *= beta;
    long i = 0;
    for (; i + 4 <= ni; i += 4) {
        double *c0 = C + i * nj, *c1 = c0 + nj, *c2 = c1 + nj, *c3 = c2 + nj;
        for (long k = 0; k < nk; k++) {
            double a0 = alpha * A[i * nk + k], a1 = alpha * A[(i + 1) * nk + k];
            double a2 = alpha * A[(i + 2) * nk + k], a3 = alpha * A[(i + 3) * nk + k];
            const double *b = B + k * nj;
            for (long j = 0; j < nj; j++) {
                double bj = b[j];
                c0[j] += a0 * bj;
                c1[j] += a1 * bj;
                c2[j] += a2 * bj;
                c3[j] += a3 * bj;
            }
        }
    }
    for (; i < ni; i++) {
        double *c = C + i * nj;
        for (long k = 0; k < nk; k++) {
            double a = alpha * A[i * nk + k];
            const double *b = B + k * nj;
            for (long j = 0; j < nj; j++)
                c[j] += a * b[j];
        }
    }
}
