void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    /* The caller guarantees the arrays do not overlap; make that
       visible to the compiler via restrict-qualified local copies. */
    double *restrict Ar = A;
    const double *restrict u1r = u1;
    const double *restrict v1r = v1;
    const double *restrict u2r = u2;
    const double *restrict v2r = v2;
    double *restrict wr = w;
    double *restrict xr = x;
    const double *restrict yr = y;
    const double *restrict zr = z;

    /* A <- A + u1*v1^T + u2*v2^T (row-major pass over A) */
    for (long i = 0; i < n; i++) {
        double *Ai = Ar + i * n;
        const double a1 = u1r[i];
        const double a2 = u2r[i];
        for (long j = 0; j < n; j++)
            Ai[j] = Ai[j] + a1 * v1r[j] + a2 * v2r[j];
    }

    /* x <- x + beta * A^T * y.
       Interchanged loops: sweep A row by row (coalesced access) and
       add row j's scaled contribution into all of x.  Each x[i] is
       still accumulated in increasing order of j. */
    for (long j = 0; j < n; j++) {
        const double *Aj = Ar + j * n;
        const double yj = yr[j];
        for (long i = 0; i < n; i++)
            xr[i] = xr[i] + beta * Aj[i] * yj;
    }

    /* x <- x + z */
    for (long i = 0; i < n; i++)
        xr[i] = xr[i] + zr[i];

    /* w <- w + alpha * A * x */
    for (long i = 0; i < n; i++) {
        const double *Ai = Ar + i * n;
        double wi = wr[i];
        for (long j = 0; j < n; j++)
            wi = wi + alpha * Ai[j] * xr[j];
        wr[i] = wi;
    }
}
