/*
 * trmm --  B := alpha * L * B
 *
 * L is the implicit unit lower triangular factor stored in A (row-major):
 *
 *     L(i,i) = 1               0 <= i < m
 *     L(k,i) = A[k*m + i]      i < k < m      (the only entries that are used)
 *     L(k,i) = 0               k < i
 *
 * A is m x m and B is m x n, both row-major; B is updated in place.
 *
 * Element-by-element semantics:
 *
 *     B(i,j) = alpha * ( B(i,j) + sum_{k=i+1}^{m-1} A[k,i] * B(k,j) )
 *
 * Every read of B(k,j) on the right-hand side satisfies k > i, i.e. a row of
 * B is only ever read by rows strictly above it.  Therefore, if the target
 * rows are processed in increasing order of i, the row currently being built
 * may be overwritten freely while all rows below it are still pristine; no
 * extra storage is needed.
 *
 * The work is laid out as column panels of NB columns and blocks of MB rows,
 * so that the destination row of a panel stays in the caches while the source
 * rows are streamed.  For each element the additions are still performed in
 * increasing k order and the multiplication by alpha is the very last
 * operation, so the sequence of floating point operations (and hence the
 * rounding) is exactly that of the naive loop nest.
 */

enum { MB = 32, NB = 256 };   /* rows per block, columns per panel */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const double * restrict aA = A;
    double * restrict aB = B;

    /* Column panels: everything done inside one panel touches only that
       panel's columns of B, so panels are completely independent. */
    for (long jb = 0; jb < n; jb += NB) {
        long jlim = jb + NB;
        if (jlim > n)
            jlim = n;
        const long jr = jlim - jb;

        /* Row blocks of L (target rows). */
        for (long ib = 0; ib < m; ib += MB) {
            long ilim = ib + MB;
            if (ilim > m)
                ilim = m;

            for (long i = ib; i < ilim; ++i) {
                double * restrict Bi = aB + i * n + jb;

                /* Bi[:] += sum_{k>i} A[k,i] * B[k,:] , k ascending. */
                for (long kb = ib; kb < m; kb += MB) {
                    long klim = kb + MB;
                    if (klim > m)
                        klim = m;

                    /* k has to satisfy k > i and k >= kb. */
                    const long k0 = (kb > i) ? kb : (i + 1);

                    for (long k = k0; k < klim; ++k) {
                        const double aki = aA[k * m + i];
                        const double * restrict Bk = aB + k * n + jb;

                        /* Rows are streamed a few steps ahead of use. */
                        if (k + 4 < m) {
                            __builtin_prefetch(aB + (k + 4) * n + jb, 0, 3);
                            __builtin_prefetch(aA + (k + 4) * m + i, 0, 3);
                        }

                        for (long j = 0; j < jr; ++j)
                            Bi[j] += aki * Bk[j];
                    }
                }

                /* Final scaling of the now finished row segment. */
                for (long j = 0; j < jr; ++j)
                    Bi[j] *= alpha;
            }
        }
    }
}
