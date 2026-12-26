/*  Copied kernel:
 *
 *      y = alpha * A * x + beta * B * x
 *
 *  A and B are n x n matrices in row-major order (element (i,j) at i*n + j);
 *  tmp, x and y are vectors of length n.  tmp receives the intermediate
 *  vector A*x (it is scratch, so its contents are not required, but this is
 *  the natural intermediate).
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    /* The arrays are guaranteed not to overlap, so restrict aliases let the
     * compiler keep values in registers across the row loop. */
    const double * restrict a  = A;
    const double * restrict b  = B;
    const double * restrict xv = x;
    double * restrict       t  = tmp;
    double * restrict       yv = y;

    const long n4 = n & ~3L;          /* largest multiple of 4 not above n */

    for (long i = 0; i < n; ++i) {
        const double *ai = a + i * n;
        const double *bi = b + i * n;

        /* Four independent partial sums per dot product give several
         * independent multiply-add chains, so the processor can overlap the
         * long-latency adds and the compiler can vectorise the loop.
         * Within each chain the accumulation order is preserved. */
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        double t0 = 0.0, t1 = 0.0, t2 = 0.0, t3 = 0.0;

        long j = 0;

        for (; j < n4; j += 4) {
            const double x0 = xv[j + 0];
            const double x1 = xv[j + 1];
            const double x2 = xv[j + 2];
            const double x3 = xv[j + 3];

            s0 += ai[j + 0] * x0;
            s1 += ai[j + 1] * x1;
            s2 += ai[j + 2] * x2;
            s3 += ai[j + 3] * x3;

            t0 += bi[j + 0] * x0;
            t1 += bi[j + 1] * x1;
            t2 += bi[j + 2] * x2;
            t3 += bi[j + 3] * x3;
        }

        /* remainder (n % 4 columns) */
        for (; j < n; ++j) {
            const double xj = xv[j];
            s0 += ai[j] * xj;
            t0 += bi[j] * xj;
        }

        const double ax = (s0 + s1) + (s2 + s3);   /* A(i,:) . x  */
        const double bx = (t0 + t1) + (t2 + t3);   /* B(i,:) . x  */

        t[i]  = ax;                                /* A*x        */
        yv[i] = alpha * ax + beta * bx;            /* result      */
    }
}
