/*
 * mm2: computes  D = alpha * A * B * C + beta * D
 *
 *   A   : ni x nk (row-major)
 *   B   : nk x nj (row-major)
 *   C   : nj x nl (row-major)
 *   D   : ni x nl (row-major, input/output)
 *   tmp : ni x nj (row-major, scratch)
 *
 * The intermediate product tmp = alpha * A * B is formed first,
 * then D = tmp * C + beta * D is accumulated in place.
 *
 * The loops use an i-k-j ordering so that the innermost loop walks
 * memory with stride 1, which is cache friendly and lets the
 * compiler auto-vectorize without any intrinsics.
 *
 * The caller guarantees that no two arrays overlap, so restrict
 * qualifiers on local copies of the pointers are valid here.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C,
         double *D)
{
    double *restrict t = tmp;
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;
    double *restrict d = D;

    /* tmp := alpha * A * B */
    for (long i = 0; i < ni; i++) {
        double *restrict ti = t + i * nj;
        const double *restrict ai = a + i * nk;

        for (long j = 0; j < nj; j++)
            ti[j] = 0.0;

        for (long k = 0; k < nk; k++) {
            const double aik = alpha * ai[k];
            const double *restrict bk = b + k * nj;
            for (long j = 0; j < nj; j++)
                ti[j] += aik * bk[j];
        }
    }

    /* D := tmp * C + beta * D */
    for (long i = 0; i < ni; i++) {
        double *restrict di = d + i * nl;
        const double *restrict ti = t + i * nj;

        for (long j = 0; j < nl; j++)
            di[j] *= beta;

        for (long k = 0; k < nj; k++) {
            const double tik = ti[k];
            const double *restrict ck = c + k * nl;
            for (long j = 0; j < nl; j++)
                di[j] += tik * ck[j];
        }
    }
}
