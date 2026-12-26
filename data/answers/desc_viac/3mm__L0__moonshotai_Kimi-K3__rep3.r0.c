/*
 * mm3: compute G = (A*B) * (C*D) using E and F as scratch.
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * All matrices are stored row-major.
 *
 * The multiply kernel uses a k/j-blocked i-k-j loop: for each output
 * element the inner products are accumulated in strictly ascending
 * order of the contracted index (exactly as the reference loops), and
 * the innermost loop runs over contiguous memory so the compiler can
 * vectorize it without any intrinsics.
 */

static void matmul(long n, long m, long p,
                   double *restrict Out,
                   const double *restrict Left,
                   const double *restrict Right)
{
    /* Out (n x m) = Left (n x p) * Right (p x m) */

    const long KB = 64;  /* block over the contracted dimension */
    const long JB = 64;  /* block over columns of Out/Right     */

    for (long i = 0; i < n * m; i++)
        Out[i] = 0.0;

    for (long k0 = 0; k0 < p; k0 += KB) {
        long kd = p - k0;
        if (kd > KB)
            kd = KB;
        for (long j0 = 0; j0 < m; j0 += JB) {
            long jd = m - j0;
            if (jd > JB)
                jd = JB;
            for (long i = 0; i < n; i++) {
                const double *lrow = Left + i * p + k0;
                double *orow = Out + i * m + j0;
                for (long k = 0; k < kd; k++) {
                    double a = lrow[k];
                    const double *rrow = Right + (k0 + k) * m + j0;
                    for (long j = 0; j < jd; j++)
                        orow[j] += a * rrow[j];
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
    matmul(ni, nj, nk, E, A, B);

    /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
    matmul(nj, nl, nm, F, C, D);

    /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
    matmul(ni, nl, nj, G, E, F);
}
