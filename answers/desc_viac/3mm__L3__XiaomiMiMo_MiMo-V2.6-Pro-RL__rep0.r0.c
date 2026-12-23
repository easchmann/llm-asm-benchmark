/*
 * mm3: chained matrix multiplication
 *
 *      E = A * B        A : ni x nk,  B : nk x nj,  E : ni x nj
 *      F = C * D        C : nj x nm,  D : nm x nl,  F : nj x nl
 *      G = E * F                             G : ni x nl
 *
 * All matrices are stored row-major: element (i, j) of a matrix with c
 * columns lives at index i * c + j.
 *
 * G is written completely, E and F are used as scratch space; their final
 * contents are irrelevant.  None of the arrays overlap.
 *
 * The kernel is a cache blocked matrix product: the output is visited in
 * MI x NJ tiles, which are cleared once and then formed as an outer product
 * over the k dimension.  The j loop is contiguous in both B and C, so the
 * compiler can auto-vectorize it; two rows of the output are handled
 * together so that each load of B is shared by two rows of the result.
 */

#define MM_MI 32    /* rows of one output tile                            */
#define MM_NJ 128   /* columns of one output tile (innermost loop length) */

/*
 * C(m x n) = A(m x k) * B(k x n), all row-major.  C is completely written.
 */
static void mm_gemm(long m, long n, long k,
                    double * restrict C,
                    const double * restrict A,
                    const double * restrict B)
{
    long I, J, p, i, j;

    for (I = 0; I < m; I += MM_MI) {
        long i2 = I + MM_MI;
        if (i2 > m) i2 = m;

        for (J = 0; J < n; J += MM_NJ) {
            long j2 = J + MM_NJ;
            if (j2 > n) j2 = n;
            long len = j2 - J;

            /* clear the output tile: (i2 - I) rows by len columns */
            for (i = I; i < i2; ++i) {
                double *crow = C + i * n + J;
                for (j = 0; j < len; ++j)
                    crow[j] = 0.0;
            }

            /* accumulate the outer product over the k dimension */
            for (p = 0; p < k; ++p) {
                const double *brow = B + p * n + J;

                i = I;
                for (; i + 2 <= i2; i += 2) {
                    double a0 = A[i * k + p];
                    double a1 = A[(i + 1) * k + p];
                    double *c0 = C + i * n + J;
                    double *c1 = c0 + n;
                    for (j = 0; j < len; ++j) {
                        double bv = brow[j];
                        c0[j] += a0 * bv;
                        c1[j] += a1 * bv;
                    }
                }
                for (; i < i2; ++i) {
                    double a0 = A[i * k + p];
                    double *c0 = C + i * n + J;
                    for (j = 0; j < len; ++j)
                        c0[j] += a0 * brow[j];
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B : (ni x nk) * (nk x nj) -> ni x nj */
    mm_gemm(ni, nj, nk, E, A, B);

    /* F = C * D : (nj x nm) * (nm x nl) -> nj x nl */
    mm_gemm(nj, nl, nm, F, C, D);

    /* G = E * F : (ni x nj) * (nj x nl) -> ni x nl */
    mm_gemm(ni, nl, nj, G, E, F);
}
