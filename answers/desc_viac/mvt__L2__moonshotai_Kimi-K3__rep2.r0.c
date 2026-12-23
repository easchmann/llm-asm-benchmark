void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /*
     * Computes x1 += A * y_1 and x2 += A^T * y_2.
     *
     * A single pass over the rows of A is used:
     *   - the dot product of row i with y_1 contributes to x1[i];
     *   - row i scaled by y_2[i] is accumulated into x2
     *     (this builds up A^T * y_2 column by column).
     *
     * The caller guarantees that no two arrays overlap, so the
     * accumulate into x2 inside the inner loop is safe.
     */
    for (long i = 0; i < n; ++i) {
        const double *row = A + i * n;
        const double t2 = y_2[i];
        double s1 = 0.0;

        for (long j = 0; j < n; ++j) {
            const double aij = row[j];
            s1 += aij * y_1[j];
            x2[j] += aij * t2;
        }

        x1[i] += s1;
    }
}
