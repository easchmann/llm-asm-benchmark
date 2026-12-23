void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* The caller guarantees none of the arrays overlap. */
    double *restrict x1r = x1;
    double *restrict x2r = x2;
    const double *restrict y1r = y_1;
    const double *restrict y2r = y_2;
    const double *restrict Ar  = A;

    /* Single pass over A, row by row (cache-friendly for row-major):
       - accumulate row i against y_1 into x1[i]
       - scatter row i against y_2 into x2 (this is the column product) */
    for (long i = 0; i < n; ++i) {
        const double *row = Ar + i * n;
        double s = 0.0;

        for (long j = 0; j < n; ++j) {
            double a = row[j];
            s      += a * y1r[j];
            x2r[j] += a * y2r[j];
        }

        x1r[i] += s;
    }
}
