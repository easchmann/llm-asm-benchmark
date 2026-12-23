void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    enum { IB = 8, JB = 256 };

    double *restrict t = tmp;
    double *restrict d = D;
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;

    for (long ii = 0; ii < ni; ii += IB) {
        const long iend = (ni - ii > IB) ? ii + IB : ni;

        /* Form tmp[ii:iend, :] = alpha * A[ii:iend, :] * B. */
        for (long jj = 0; jj < nj; jj += JB) {
            const long jend = (nj - jj > JB) ? jj + JB : nj;
            const long width = jend - jj;

            for (long i = ii; i < iend; ++i) {
                double *restrict tj = t + i * nj + jj;
                for (long j = 0; j < width; ++j)
                    tj[j] = 0.0;
            }

            for (long k = 0; k < nk; ++k) {
                const double *restrict bj = b + k * nj + jj;

                for (long i = ii; i < iend; ++i) {
                    double *restrict tj = t + i * nj + jj;
                    const double av = alpha * a[i * nk + k];

                    for (long j = 0; j < width; ++j)
                        tj[j] += av * bj[j];
                }
            }
        }

        /* Update D[ii:iend, :] using the completed tmp rows. */
        for (long jj = 0; jj < nl; jj += JB) {
            const long jend = (nl - jj > JB) ? jj + JB : nl;
            const long width = jend - jj;

            for (long i = ii; i < iend; ++i) {
                double *restrict dj = d + i * nl + jj;
                for (long j = 0; j < width; ++j)
                    dj[j] *= beta;
            }

            for (long k = 0; k < nj; ++k) {
                const double *restrict cj = c + k * nl + jj;

                for (long i = ii; i < iend; ++i) {
                    double *restrict dj = d + i * nl + jj;
                    const double tv = t[i * nj + k];

                    for (long j = 0; j < width; ++j)
                        dj[j] += tv * cj[j];
                }
            }
        }
    }
}
