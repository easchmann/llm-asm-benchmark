/* mm2: D = alpha * (A * B) * C + beta * D
 *
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj
 * All matrices are row-major.
 */
void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    long i, j, k;

    /* tmp = alpha * (A * B) */
    for (i = 0; i < ni; i++) {
        double *t = tmp + i * nj;
        const double *a = A + i * nk;

        for (j = 0; j < nj; j++)
            t[j] = 0.0;

        for (k = 0; k < nk; k++) {
            double av = a[k];
            const double *b = B + k * nj;
            for (j = 0; j < nj; j++)
                t[j] += av * b[j];
        }

        for (j = 0; j < nj; j++)
            t[j] *= alpha;
    }

    /* D = tmp * C + beta * D */
    for (i = 0; i < ni; i++) {
        const double *t = tmp + i * nj;
        double *d = D + i * nl;

        for (j = 0; j < nl; j++)
            d[j] *= beta;

        for (k = 0; k < nj; k++) {
            double tv = t[k];
            const double *c = C + k * nl;
            for (j = 0; j < nl; j++)
                d[j] += tv * c[j];
        }
    }
}
