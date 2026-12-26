/*
 *  mvt -  x1 <- x1 + A  * y_1
 *         x2 <- x2 + A' * y_2
 *
 *  A is an n x n matrix in row-major order (element (i, j) = A[i*n + j]).
 *  x1 and x2 are updated in place (their incoming values are kept).
 *
 *  The loop tiling is only for cache locality (the y_1 / x2 pieces stay
 *  hot in L1 while a row of A is streamed once).  The order in which the
 *  arithmetic is performed is left unchanged with respect to a plain
 *  reference implementation:
 *
 *      x1[i] += A[i][0]*y_1[0] + A[i][1]*y_1[1] + ... + A[i][n-1]*y_1[n-1]
 *      x2[j] += A[0][j]*y_2[0], then += A[1][j]*y_2[1], ... (i increasing)
 *
 *  so every output element is obtained with exactly the same sequence of
 *  floating-point operations as the naive double loop would produce.
 */

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    const long rb = 8;    /* rows per tile                       */
    const long cb = 256;  /* columns per tile                    */

    /* The caller guarantees that none of the arrays overlap; the local
       'restrict' copies give the compiler that knowledge as well, while
       keeping the function definition exactly as specified.  From here on
       the arrays are accessed exclusively through these pointers.        */
    double * restrict rx1 = x1;
    double * restrict rx2 = x2;
    const double * restrict ry1 = y_1;
    const double * restrict ry2 = y_2;
    const double * restrict rA = A;

    double acc[8];            /* at least rb entries                       */
    long i0, i1, j0, j1, i, k, len;

    for (i0 = 0; i0 < n; i0 += rb) {
        i1 = i0 + rb;
        if (i1 > n) i1 = n;

        /* fetch the part of x1 we are going to update */
        for (i = i0; i < i1; ++i)
            acc[i - i0] = rx1[i];

        for (j0 = 0; j0 < n; j0 += cb) {
            j1 = j0 + cb;
            if (j1 > n) j1 = n;
            len = j1 - j0;

            for (i = i0; i < i1; ++i) {
                const double *row = rA + i * n + j0;
                const double *yv  = ry1 + j0;
                double *xp = rx2 + j0;
                double s = acc[i - i0];
                double t = ry2[i];

                /* x1[i] += A[i][j0 .. j1-1] . y_1[j0 .. j1-1]  */
                for (k = 0; k < len; ++k)
                    s += row[k] * yv[k];
                acc[i - i0] = s;

                /* x2[j0 .. j1-1] += A[i][j0 .. j1-1] * y_2[i]  */
                for (k = 0; k < len; ++k)
                    xp[k] += row[k] * t;
            }
        }

        /* write back the updated part of x1 */
        for (i = i0; i < i1; ++i)
            rx1[i] = acc[i - i0];
    }
}
