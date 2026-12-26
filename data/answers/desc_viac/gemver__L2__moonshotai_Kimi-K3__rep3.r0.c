/* gemver: A = A + u1 v1^T + u2 v2^T
 *         x = x + beta A^T y + z
 *         w = w + alpha A x
 *
 * A is n x n, row-major: element (i, j) is A[i*n + j].
 * All vectors have n elements. No two arrays overlap.
 */

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* Step 1: A = A + u1 v1^T + u2 v2^T */
    for (i = 0; i < n; i++) {
        double *Ai = A + i * n;
        double a1 = u1[i];
        double a2 = u2[i];
        for (j = 0; j < n; j++) {
            Ai[j] += a1 * v1[j] + a2 * v2[j];
        }
    }

    /* Step 2: x = x + beta A^T y + z  (uses the updated A) */
    for (i = 0; i < n; i++) {
        double t = 0.0;
        for (j = 0; j < n; j++) {
            t += A[j * n + i] * y[j];
        }
        x[i] += beta * t + z[i];
    }

    /* Step 3: w = w + alpha A x  (uses the updated A and x) */
    for (i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        double t = 0.0;
        for (j = 0; j < n; j++) {
            t += Ai[j] * x[j];
        }
        w[i] += alpha * t;
    }
}
