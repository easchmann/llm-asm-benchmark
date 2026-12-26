/* BiCG kernel: s = A^T r, q = A p */
#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* Initialize s (A^T r accumulator) */
    for (j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    /* Sweep over rows of A once:
       - compute q[i] = row_i(A) . p
       - accumulate s += A[i][j] * r[i]
       This layout keeps A accesses row-major streaming. */
    for (i = 0; i < n; i++) {
        const double *Ai = A + (size_t)i * (size_t)m;
        const double ri = r[i];
        double acc = 0.0;

        for (j = 0; j < m; j++) {
            double aij = Ai[j];
            acc += aij * p[j];
            s[j] += aij * ri;
        }

        q[i] = acc;
    }
}
