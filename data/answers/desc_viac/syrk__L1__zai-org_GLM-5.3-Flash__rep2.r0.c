#include <math.h>

/*
 * syrk: C <- beta * C + alpha * A * A^T, updating only the lower triangle
 * (including the diagonal) of C. Both matrices are stored row-major:
 * element (i, j) of a matrix with c columns is at index i*c + j.
 * C is input and output; entries above the diagonal are left unchanged.
 * C and A do not overlap. n >= 1 and m >= 1.
 */
void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;

    const double *Ai = A;
    for (i = 0; i < n; i++, Ai += m) {
        double *Crow = C + (size_t)i * (size_t)n;

        const double *Aj = A;
        for (j = 0; j <= i; j++, Aj += m) {
            double s = 0.0;
            for (k = 0; k < m; k++) {
                s += Ai[k] * Aj[k];
            }
            Crow[j] = beta * Crow[j] + alpha * s;
        }
    }
}
