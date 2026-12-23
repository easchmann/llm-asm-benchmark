void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B */
    for (long i = 0; i < ni; ++i) {
        double *e_row = E + i * nj;
        const double *a_row = A + i * nk;

        for (long j = 0; j < nj; ++j)
            e_row[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double aik = a_row[k];
            const double *b_row = B + k * nj;

            for (long j = 0; j < nj; ++j)
                e_row[j] += aik * b_row[j];
        }
    }

    /* F = C * D */
    for (long j = 0; j < nj; ++j) {
        double *f_row = F + j * nl;
        const double *c_row = C + j * nm;

        for (long l = 0; l < nl; ++l)
            f_row[l] = 0.0;

        for (long m = 0; m < nm; ++m) {
            const double cjm = c_row[m];
            const double *d_row = D + m * nl;

            for (long l = 0; l < nl; ++l)
                f_row[l] += cjm * d_row[l];
        }
    }

    /* G = E * F */
    for (long i = 0; i < ni; ++i) {
        double *g_row = G + i * nl;
        const double *e_row = E + i * nj;

        for (long l = 0; l < nl; ++l)
            g_row[l] = 0.0;

        for (long j = 0; j < nj; ++j) {
            const double eij = e_row[j];
            const double *f_row = F + j * nl;

            for (long l = 0; l < nl; ++l)
                g_row[l] += eij * f_row[l];
        }
    }
}
