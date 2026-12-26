/* gemver: 
 *   1) A = A + u1*v1' + u2*v2'
 *   2) x = x + beta*A'*y + z
 *   3) w = w + alpha*A*x
 *
 * A is n x n, row-major: element (i, j) is A[i*n + j].
 * All arrays have n elements and do not overlap.
 */

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* restrict-qualified local aliases: the caller guarantees no overlap */
    double       *restrict Ar = A;
    const double *restrict u1r = u1;
    const double *restrict v1r = v1;
    const double *restrict u2r = u2;
    const double *restrict v2r = v2;
    double       *restrict wr = w;
    double       *restrict xr = x;
    const double *restrict yr = y;
    const double *restrict zr = z;

    /* Step 1: A += u1*v1' + u2*v2' */
    for (i = 0; i < n; i++) {
        double *restrict Arow = Ar + i * n;
        const double a = u1r[i];
        const double b = u2r[i];
        for (j = 0; j < n; j++) {
            Arow[j] += a * v1r[j] + b * v2r[j];
        }
    }

    /* Step 2: x += beta*A'*y + z
     * First fold z into x, then accumulate A'*y row by row:
     * x[j] += beta * y[i] * A[i*n + j]  over all i.
     */
    for (j = 0; j < n; j++) {
        xr[j] += zr[j];
    }
    for (i = 0; i < n; i++) {
        const double *restrict Arow = Ar + i * n;
        const double t = beta * yr[i];
        for (j = 0; j < n; j++) {
            xr[j] += t * Arow[j];
        }
    }

    /* Step 3: w += alpha*A*x  (using the updated x) */
    for (i = 0; i < n; i++) {
        const double *restrict Arow = Ar + i * n;
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += Arow[j] * xr[j];
        }
        wr[i] += alpha * s;
    }
}
