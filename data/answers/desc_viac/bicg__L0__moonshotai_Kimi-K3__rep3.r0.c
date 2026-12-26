/*
 * bicg: BicG kernel operation.
 *
 * s[j] = sum_i r[i] * A[i][j]
 * q[i] = sum_j A[i][j] * p[j]
 *
 * A is an n x m row-major matrix; element (i, j) is at A[i*m + j].
 * s and p have m elements; q and r have n elements.
 */
void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    for (long i = 0; i < m; i++)
        s[i] = 0.0;

    for (long i = 0; i < n; i++) {
        double qi = 0.0;
        double ri = r[i];
        const double *Ai = A + i * m;
        for (long j = 0; j < m; j++) {
            s[j] = s[j] + ri * Ai[j];
            qi = qi + Ai[j] * p[j];
        }
        q[i] = qi;
    }
}
