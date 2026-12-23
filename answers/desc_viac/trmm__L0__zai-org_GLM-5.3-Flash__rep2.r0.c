/*
 * trmm: B <- alpha * (unit-lower-triangular solve applied columnwise as in
 * the reference): for each (i,j),
 *   B[i,j] = alpha * (B[i,j] + sum_{k>i} A[k,i] * B[k,j])
 * with A unit lower triangular, both matrices row-major.
 *
 * Strategy: process A in blocks of IB rows of "target" rows i, and blocks of
 * JB columns of B. The needed target rows are staged in a small L1-resident
 * buffer, accumulated across all k (in ascending k order, exactly matching
 * the reference's rounding sequence per element), then written back scaled
 * by alpha. Source rows k > i are always untouched originals when read,
 * because rows are only overwritten by the block that owns them.
 */

#define TRMM_IB 16
#define TRMM_JB 128

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const double *restrict Ar = A;
    double *restrict Br = B;

    double buf[TRMM_IB * TRMM_JB];

    for (long i0 = 0; i0 < m; i0 += TRMM_IB) {
        long i1 = i0 + TRMM_IB;
        if (i1 > m) i1 = m;
        const long ib = i1 - i0;

        for (long j0 = 0; j0 < n; j0 += TRMM_JB) {
            long j1 = j0 + TRMM_JB;
            if (j1 > n) j1 = n;
            const long jb = j1 - j0;

            /* Load B[i0:i1, j0:j1] (original values) into the buffer. */
            for (long t = 0; t < ib; t++) {
                const double *restrict src =
                    Br + (unsigned long)(i0 + t) * (unsigned long)n + j0;
                double *restrict dst = buf + t * TRMM_JB;
                for (long j = 0; j < jb; j++)
                    dst[j] = src[j];
            }

            /* Contributions from source rows inside the same i-block.
             * For target row i these cover k = i+1 .. i1-1, in ascending
             * k order; the source rows are the original values in buf. */
            for (long k = i0 + 1; k < i1; k++) {
                const double *restrict bk = buf + (k - i0) * TRMM_JB;
                const double *restrict ak =
                    Ar + (unsigned long)k * (unsigned long)m;
                for (long i = i0; i < k; i++) {
                    const double a = ak[i]; /* A[k,i], stricly below diagonal */
                    double *restrict bi = buf + (i - i0) * TRMM_JB;
                    for (long j = 0; j < jb; j++)
                        bi[j] += a * bk[j];
                }
            }

            /* Contributions from source rows k >= i1, still untouched in B.
             * For target row i these cover k = i1 .. m-1, ascending. A row k
             * is read contiguously, giving good locality for A as well. */
            for (long k = i1; k < m; k++) {
                const double *restrict bk =
                    Br + (unsigned long)k * (unsigned long)n + j0;
                const double *restrict ak =
                    Ar + (unsigned long)k * (unsigned long)m;
                for (long t = 0; t < ib; t++) {
                    const double a = ak[i0 + t]; /* A[k, i0+t] */
                    double *restrict bi = buf + t * TRMM_JB;
                    for (long j = 0; j < jb; j++)
                        bi[j] += a * bk[j];
                }
            }

            /* Write back: multiply by alpha once, after all terms. */
            for (long t = 0; t < ib; t++) {
                const double *restrict bi = buf + t * TRMM_JB;
                double *restrict dst =
                    Br + (unsigned long)(i0 + t) * (unsigned long)n + j0;
                for (long j = 0; j < jb; j++)
                    dst[j] = alpha * bi[j];
            }
        }
    }
}
