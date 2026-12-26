void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    double *restrict e = E;
    const double *restrict a = A;
    const double *restrict b = B;
    double *restrict f = F;
    const double *restrict c = C;
    const double *restrict d = D;
    double *restrict g = G;

    /* E = A * B */
    for (long i = 0; i < ni; ++i) {
        double *er = e + i * nj;
        const double *ar = a + i * nk;

        for (long j = 0; j < nj; ++j)
            er[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double aik = ar[k];
            const double *br = b + k * nj;

            for (long j = 0; j < nj; ++j)
                er[j] += aik * br[j];
        }
    }

    /* F = C * D */
    for (long i = 0; i < nj; ++i) {
        double *fr = f + i * nl;
        const double *cr = c + i * nm;

        for (long j = 0; j < nl; ++j)
            fr[j] = 0.0;

        for (long k = 0; k < nm; ++k) {
            const double cik = cr[k];
            const double *dr = d + k * nl;

            for (long j = 0; j < nl; ++j)
                fr[j] += cik * dr[j];
        }
    }

    /* G = E * F */
    for (long i = 0; i < ni; ++i) {
        double *gr = g + i * nl;
        const double *er = e + i * nj;

        for (long j = 0; j < nl; ++j)
            gr[j] = 0.0;

        for (long k = 0; k < nj; ++k) {
            const double eik = er[k];
            const double *fr = f + k * nl;

            for (long j = 0; j < nl; ++j)
                gr[j] += eik * fr[j];
        }
    }
}
