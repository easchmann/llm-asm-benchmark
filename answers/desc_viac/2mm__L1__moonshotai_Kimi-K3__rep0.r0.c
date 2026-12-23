/*
 * mm2 -- two successive matrix multiplications (PolyBench-style 2MM):
 *
 *    tmp = alpha * A * B        A: ni x nk, B: nk x nj, tmp: ni x nj
 *    D   = beta  * D + tmp * C  C: nj x nl, D: ni x nl
 *
 * All matrices are stored row-major and do not overlap.
 * D is read and written; tmp is scratch.
 *
 * The loops use the i-k-j ordering, so the innermost loop walks
 * sequentially along a row of B (resp. C) and a row of tmp (resp. D).
 * This is cache friendly and lets the compiler auto-vectorize the
 * inner loop without any intrinsics.  For every output element the
 * products are accumulated in increasing k order, exactly as in the
 * straightforward i-j-k formulation.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    /* Restrict-qualified local aliases (the caller guarantees
     * that no two arrays overlap). */
    double       *restrict t = tmp;
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;
    double       *restrict d = D;

    for (long i = 0; i < ni; ++i) {
        /* row i of tmp = alpha * (row i of A) * B */
        double *restrict ti       = t + i * nj;
        const double *restrict ai = a + i * nk;

        for (long j = 0; j < nj; ++j)
            ti[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double aik          = ai[k];
            const double *restrict bk = b + k * nj;
            for (long j = 0; j < nj; ++j)
                ti[j] += aik * bk[j];
        }

        for (long j = 0; j < nj; ++j)
            ti[j] *= alpha;

        /* row i of D = beta * (row i of D) + (row i of tmp) * C */
        double *restrict di = d + i * nl;

        for (long j = 0; j < nl; ++j)
            di[j] *= beta;

        for (long k = 0; k < nj; ++k) {
            const double tik          = ti[k];
            const double *restrict ck = c + k * nl;
            for (long j = 0; j < nl; ++j)
                di[j] += tik * ck[j];
        }
    }
}
