/*
 * syrk: symmetric rank-k update of the lower triangle of C.
 *
 *   C : n x n, row-major (input and output)
 *   A : n x m, row-major
 *
 *   for i = 0 .. n-1
 *       for j = 0 .. i
 *           C[i*n + j] = beta * C[i*n + j]
 *                        + alpha * sum_{k=0}^{m-1} A[i*m + k] * A[j*m + k]
 *
 * Entries of C with j > i are never read or written.
 */

/* Dot product of two rows of A.  Eight independent accumulators are used so
 * that the additions of one accumulator do not form a dependency chain that
 * would limit the throughput to one element per add latency; the compiler is
 * free to vectorise this loop as well.  The partial sums are combined at the
 * end (a fixed, non-reassociated order), so this is just the ordinary sum
 * over k, up to rounding differences of about one ulp. */
static inline double rows_dot(long m, const double *a, const double *b)
{
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;
    long k = 0;

    for (; k + 7 < m; k += 8) {
        s0 += a[k    ] * b[k    ];
        s1 += a[k + 1] * b[k + 1];
        s2 += a[k + 2] * b[k + 2];
        s3 += a[k + 3] * b[k + 3];
        s4 += a[k + 4] * b[k + 4];
        s5 += a[k + 5] * b[k + 5];
        s6 += a[k + 6] * b[k + 6];
        s7 += a[k + 7] * b[k + 7];
    }
    for (; k + 3 < m; k += 4) {
        s0 += a[k    ] * b[k    ];
        s1 += a[k + 1] * b[k + 1];
        s2 += a[k + 2] * b[k + 2];
        s3 += a[k + 3] * b[k + 3];
    }
    for (; k < m; ++k) {
        s0 += a[k] * b[k];
    }

    return ((s0 + s1) + (s2 + s3)) + ((s4 + s5) + (s6 + s7));
}

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long nb, i0, j0;

    if (n <= 0 || m <= 0) {
        return;
    }

    /*
     * Blocking over rows: all dot products between two blocks of rows of A
     * are computed at once, so the rows of A that belong to those two blocks
     * are loaded once and then reused.  Pick the block size so that these
     * rows (2*nb*m doubles, roughly 256 KiB) comfortably fit in cache.
     */
    nb = 16384 / m;
    if (nb > 64) nb = 64;
    if (nb <  4) nb =  4;
    if (nb >  n) nb = n;

    for (i0 = 0; i0 < n; i0 += nb) {
        const long imax = (i0 + nb < n) ? i0 + nb : n;

        /* j-blocks: for a j-block strictly left of the i-block every pair 
           satisfies j <= i; for the j-block on the diagonal we clip j <= i
           inside the loop below. */
        for (j0 = 0; j0 <= i0; j0 += nb) {
            const long jmax = (j0 + nb < n) ? j0 + nb : n;
            long i;

            for (i = i0; i < imax; ++i) {
                const double *Ai = A + i * m;
                double *Ci = C + i * n;
                const long jhi = (i < jmax - 1) ? i : jmax - 1;
                long j;

                for (j = j0; j <= jhi; ++j) {
                    const double s = rows_dot(m, Ai, A + j * m);
                    Ci[j] = beta * Ci[j] + alpha * s;
                }
            }
        }
    }
}
