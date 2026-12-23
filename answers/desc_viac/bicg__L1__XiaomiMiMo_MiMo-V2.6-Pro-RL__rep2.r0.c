/*
 * bicg.c
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A  : n x m matrix, row major,  A(i, j) = A[i*m + j]
 * s, p : length m   (s is output only)
 * q, r : length n   (q is output only)
 *
 * Computes
 *     q[i] = sum_{j=0..m-1} A(i, j) * p[j]     (q = A  * p)
 *     s[j] = sum_{i=0..n-1} r[i] * A(i, j)     (s = A^T * r)
 *
 * Plain C11, no library headers, no intrinsics, no inline assembly.
 */

void bicg(long m, long n,
          const double *A,
          double *s,
          double *q,
          const double *p,
          const double *r)
{
    /*
     * By contract the five arrays never overlap.  Copying the parameters
     * into restrict-qualified locals tells the compiler as much, so the
     * inner loops may be vectorised.  All accesses below go through these
     * locals only, which is what restrict requires.
     */
    double       * const restrict Sp = s;
    double       * const restrict Qp = q;
    const double * const restrict Ap = A;
    const double * const restrict Pp = p;
    const double * const restrict Rp = r;

    long i;
    long j;

    /* s := 0 */
    for (j = 0; j < m; ++j) {
        Sp[j] = 0.0;
    }

    for (i = 0; i < n; ++i) {
        const double * const Arow = Ap + i * m;   /* row i of A, contiguous */
        const double r_i = Rp[i];
        double sum = 0.0;

        /* q[i] = sum_j Arow[j] * Pp[j], accumulated in increasing j */
        for (j = 0; j < m; ++j) {
            sum += Arow[j] * Pp[j];
        }
        Qp[i] = sum;

        /* s[j] += r_i * Arow[j]  -- j-independent, hence vectorisable */
        for (j = 0; j < m; ++j) {
            Sp[j] += r_i * Arow[j];
        }
    }
}
