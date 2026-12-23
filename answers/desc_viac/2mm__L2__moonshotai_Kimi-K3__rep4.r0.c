/* mm2: D = alpha * A * B * C + beta * D
 *
 * Row-major layouts:
 *   A : ni x nk, B : nk x nj, C : nj x nl, D : ni x nl
 *   tmp : ni x nj scratch, used to hold alpha * A * B.
 *
 * Both stages use the i-k-j loop order so that the innermost loop
 * walks contiguous rows, which is cache-friendly and vectorizable.
 */

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    /* Local restrict-qualified aliases (the caller guarantees no overlap). */
    double *restrict t = tmp;
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;
    double *restrict d = D;

    /* t = alpha * A * B  (ni x nj) */
    for (long i = 0; i < ni; ++i) {
        double *restrict ti = t + i * nj;
        const double *restrict ai = a + i * nk;

        for (long j = 0; j < nj; ++j)
            ti[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double aik = alpha * ai[k];
            const double *restrict bk = b + k * nj;
            for (long j = 0; j < nj; ++j)
                ti[j] += aik * bk[j];
        }
    }

    /* d = t * C + beta * d  (ni x nl) */
    for (long i = 0; i < ni; ++i) {
        double *restrict di = d + i * nl;
        const double *restrict ti = t + i * nj;

        for (long l = 0; l < nl; ++l)
            di[l] *= beta;

        for (long j = 0; j < nj; ++j) {
            const double tij = ti[j];
            const double *restrict cj = c + j * nl;
            for (long l = 0; l < nl; ++l)
                di[l] += tij * cj[l];
        }
    }
}
