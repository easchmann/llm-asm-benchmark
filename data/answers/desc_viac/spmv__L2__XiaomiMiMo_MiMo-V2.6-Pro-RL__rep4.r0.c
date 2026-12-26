/* Sparse matrix-vector product in CSR format:  y = M * x.
 *
 * M is nrows x ncols, stored in compressed sparse row (CSR) format:
 *   rowptr[i] .. rowptr[i+1]-1  index the entries of row i in col/val.
 * Rows may be empty; every entry of y is written (empty rows yield 0.0).
 */

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    long i;

    (void)ncols;   /* ncols only bounds the domain of x */

    for (i = 0; i < nrows; ++i) {
        const long kbeg = rowptr[i];
        const long kend = rowptr[i + 1];
        long k = kbeg;
        double s = 0.0;

        /* Main loop: four entries per iteration to expose the independent
         * gathers/multiplies while keeping the loop overhead low.
         * Overflow-safe test:  kend - k >= 4 */
        for (; kend - k >= 4; k += 4) {
            const long c0 = col[k];
            const long c1 = col[k + 1];
            const long c2 = col[k + 2];
            const long c3 = col[k + 3];

            const double a0 = val[k] * x[c0];
            const double a1 = val[k + 1] * x[c1];
            const double a2 = val[k + 2] * x[c2];
            const double a3 = val[k + 3] * x[c3];

            s += (a0 + a1) + (a2 + a3);
        }

        /* Remainder (including the whole row if it is short or empty). */
        for (; k < kend; ++k) {
            s += val[k] * x[col[k]];
        }

        y[i] = s;
    }
}
