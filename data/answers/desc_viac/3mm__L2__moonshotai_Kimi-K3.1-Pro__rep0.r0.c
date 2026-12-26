void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    long i, j, k, l, m;

    /* E = A * B */
    for (i = 0; i < ni; ++i) {
        double *e_row = E + i * nj;

        for (j = 0; j < nj; ++j)
            e_row[j] = 0.0;

        for (k = 0; k < nk; ++k) {
            const double a_ik = A[i * nk + k];
            const double *b_row = B + k * nj;

            for (j = 0; j < nj; ++j)
                e_row[j] += a_ik * b_row[j];
        }
    }

    /* F = C * D */
    for (j = 0; j < nj; ++j) {
        double *f_row = F + j * nl;

        for (l = 0; l < nl; ++l)
            f_row[l] = 0.0;

        for (m = 0; m < nm; ++m) {
            const double c_jm = C[j * nm + m];
            const double *d_row = D + m * nl;

            for (l = 0; l < nl; ++l)
                f_row[l] += c_jm * d_row[l];
        }
    }

    /* G = E * F */
    for (i = 0; i < ni; ++i) {
        const double *e_row = E + i * nj;
        double *g_row = G + i * nl;

        for (l = 0; l < nl; ++l)
            g_row[l] = 0.0;

        for (j = 0; j < nj; ++j) {
            const double e_ij = e_row[j];
            const double *f_row = F + j * nl;

            for (l = 0; l < nl; ++l)
                g_row[l] += e_ij * f_row[l];
        }
    }
}
