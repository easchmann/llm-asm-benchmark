void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    long i, j, k;

    /* E = A * B */
    for (i = 0; i < ni; ++i) {
        double *e_row = E + i * nj;
        const double *a_row = A + i * nk;

        for (j = 0; j < nj; ++j)
            e_row[j] = 0.0;

        for (k = 0; k < nk; ++k) {
            const double aik = a_row[k];
            const double *b_row = B + k * nj;

            for (j = 0; j < nj; ++j)
                e_row[j] += aik * b_row[j];
        }
    }

    /* F = C * D */
    for (i = 0; i < nj; ++i) {
        double *f_row = F + i * nl;
        const double *c_row = C + i * nm;

        for (j = 0; j < nl; ++j)
            f_row[j] = 0.0;

        for (k = 0; k < nm; ++k) {
            const double cik = c_row[k];
            const double *d_row = D + k * nl;

            for (j = 0; j < nl; ++j)
                f_row[j] += cik * d_row[j];
        }
    }

    /* G = E * F */
    for (i = 0; i < ni; ++i) {
        double *g_row = G + i * nl;
        const double *e_row = E + i * nj;

        for (j = 0; j < nl; ++j)
            g_row[j] = 0.0;

        for (k = 0; k < nj; ++k) {
            const double eik = e_row[k];
            const double *f_row = F + k * nl;

            for (j = 0; j < nl; ++j)
                g_row[j] += eik * f_row[j];
        }
    }
}
