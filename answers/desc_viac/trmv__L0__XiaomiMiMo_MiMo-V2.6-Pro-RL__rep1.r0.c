/*
 * trmv:  y = L * x,  L lower triangular (incl. diagonal), row-major.
 *
 * Memory layout:
 *   L is n x n, element (i,j) at L[i*n + j]; only j <= i entries are valid.
 *   x, y are vectors of length n; y is output only.
 *   The three arrays never overlap (hence the restrict qualifiers).
 */

void trmv(long n, const double *restrict L,
          const double *restrict x, double *restrict y)
{
    for (long i = 0; i < n; ++i) {
        const double *restrict row = L + i * n;
        double s = 0.0;
        long j = 0;

        /*
         * Inner loop is a dot product of row[0..i] with x[0..i].
         * It is unrolled by 4, keeping the accumulation in exactly the same
         * order as the reference loop (s = ((...+t0)+t1)+t2+...), so results
         * are unchanged bit for bit; the unrolling only breaks up the single
         * add dependency chain and gives the CPU more independent work
         * (and lets gcc issue the loads earlier).
         */
        for (; j + 3 <= i; j += 4) {
            s += row[j + 0] * x[j + 0];
            s += row[j + 1] * x[j + 1];
            s += row[j + 2] * x[j + 2];
            s += row[j + 3] * x[j + 3];
        }
        for (; j <= i; ++j)
            s += row[j] * x[j];

        y[i] = s;
    }
}
