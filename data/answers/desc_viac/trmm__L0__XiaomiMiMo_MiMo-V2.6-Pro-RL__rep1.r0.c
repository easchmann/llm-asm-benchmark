/*
 * trmm:  B := alpha * L * B
 *
 * A is an m x m unit lower triangular matrix (row-major), only the strictly
 * lower part of A is referenced (diagonal of L is 1, entries above are ignored).
 * B is an m x n matrix (row-major) and is overwritten in place with the result.
 *
 * Element (i, j) of a row-major matrix with c columns is at index i*c + j.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* A and B are known not to overlap; the local qualified copies make this
       visible to the optimiser (the required signature stays untouched). */
    const double * restrict AR = A;
    double * restrict BR = B;

    /* Cache blocking:
         MB  rows of B handled as one tile,
         CB  columns of B handled as one tile.  */
    enum { MB = 16, CB = 64 };

    for (long j0 = 0; j0 < n; j0 += CB) {
        long nb = n - j0;
        if (nb > CB) nb = CB;

        for (long i0 = 0; i0 < m; i0 += MB) {
            long ib = m - i0;
            if (ib > MB) ib = MB;
            const long i1 = i0 + ib;

            /*
             * (1) Intra-tile triangular update.
             *
             * Rows of the tile are consumed from top to bottom, therefore every
             * row k > i that is used as a source is still original when it is
             * read.  The additions for a given row are done in ascending k
             * order, exactly like the reference loop.
             */
            for (long i = i0; i < i1; i++) {
                double * restrict Bi = BR + i * n + j0;
                for (long k = i + 1; k < i1; k++) {
                    const double a = AR[k * m + i];
                    const double * restrict Bk = BR + k * n + j0;
                    for (long j = 0; j < nb; j++)
                        Bi[j] += a * Bk[j];
                }
            }

            /*
             * (2) Update of the tile with the rows underneath it.
             *
             * Those rows (k >= i1) have not been written yet, so they still hold
             * their original values.  The k loop is outer and the i loop inner,
             * which makes the A accesses contiguous (Ak[i0..i1)], keeps one row
             * of B hot for all targets, and keeps the mb x nb target tile inside
             * L1 while it is being updated in ascending k order.
             */
            for (long k = i1; k < m; k++) {
                const double * restrict Bk = BR + k * n + j0;
                const double * restrict Ak = AR + k * m;
                for (long i = i0; i < i1; i++) {
                    const double a = Ak[i];
                    double * restrict Bi = BR + i * n + j0;
                    for (long j = 0; j < nb; j++)
                        Bi[j] += a * Bk[j];
                }
            }

            /*
             * (3) Scale the completed rows once by alpha.
             */
            for (long i = i0; i < i1; i++) {
                double * restrict Bi = BR + i * n + j0;
                for (long j = 0; j < nb; j++)
                    Bi[j] *= alpha;
            }
        }
    }
}
