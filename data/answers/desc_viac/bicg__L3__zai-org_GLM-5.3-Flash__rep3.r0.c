#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    long i, j;

    /* s = A^T * r  (m elements), q = A * p  (n elements) */

    for (j = 0; j < m; j++)
        s[j] = 0.0;

    /* Process row by row so that each element of A is read only once:
       it contributes to q[i] (row dot product with p) and to s[j]
       (accumulating the transpose product with r[i]). */
    for (i = 0; i < n; i++) {
        const double *row = A + (long)i * m;
        double ri = r[i];
        double acc = 0.0;

        for (j = 0; j < m; j++) {
            double aij = row[j];
            acc += aij * p[j];
            s[j] += aij * ri;
        }

        q[i] = acc;
    }
}
