void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    enum { IB = 16, JB = 128 };
    double sums[IB * JB];

    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;
    double *restrict t = tmp;
    double *restrict d = D;

    /* tmp = alpha * A * B, using cache-sized accumulation tiles. */
    for (long ii = 0; ii < ni; ii += IB) {
        const long icount = (ni - ii < IB) ? ni - ii : IB;

        for (long jj = 0; jj < nj; jj += JB) {
            const long jcount = (nj - jj < JB) ? nj - jj : JB;

            for (long bi = 0; bi < icount; ++bi) {
                double *s = sums + bi * JB;
                for (long j = 0; j < jcount; ++j)
                    s[j] = 0.0;
            }

            for (long k = 0; k < nk; ++k) {
                const double *br = b + k * nj + jj;

                for (long bi = 0; bi < icount; ++bi) {
                    const long i = ii + bi;
                    const double av = a[i * nk + k];
                    double *s = sums + bi * JB;

                    for (long j = 0; j < jcount; ++j)
                        s[j] += av * br[j];
                }
            }

            for (long bi = 0; bi < icount; ++bi) {
                const long i = ii + bi;
                const double *s = sums + bi * JB;
                double *tr = t + i * nj + jj;

                for (long j = 0; j < jcount; ++j)
                    tr[j] = alpha * s[j];
            }
        }
    }

    /* D = beta * D + tmp * C. */
    for (long ii = 0; ii < ni; ii += IB) {
        const long icount = (ni - ii < IB) ? ni - ii : IB;

        for (long jj = 0; jj < nl; jj += JB) {
            const long jcount = (nl - jj < JB) ? nl - jj : JB;

            for (long bi = 0; bi < icount; ++bi) {
                double *s = sums + bi * JB;
                for (long j = 0; j < jcount; ++j)
                    s[j] = 0.0;
            }

            for (long k = 0; k < nj; ++k) {
                const double *cr = c + k * nl + jj;

                for (long bi = 0; bi < icount; ++bi) {
                    const long i = ii + bi;
                    const double tv = t[i * nj + k];
                    double *s = sums + bi * JB;

                    for (long j = 0; j < jcount; ++j)
                        s[j] += tv * cr[j];
                }
            }

            for (long bi = 0; bi < icount; ++bi) {
                const long i = ii + bi;
                const double *s = sums + bi * JB;
                double *dr = d + i * nl + jj;

                for (long j = 0; j < jcount; ++j)
                    dr[j] = beta * dr[j] + s[j];
            }
        }
    }
}
