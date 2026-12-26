void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)
{
    long i, j, k, l;

    /* tmp = alpha * (A * B) */
    for (i = 0; i < ni; i++) {
        /* initialize row i of tmp to zero */
        for (j = 0; j < nj; j++) {
            tmp[i * nj + j] = 0.0;
        }
        for (k = 0; k < nk; k++) {
            double A_ik = A[i * nk + k];
            const double *B_k = B + k * nj;
            for (j = 0; j < nj; j++) {
                tmp[i * nj + j] += A_ik * B_k[j];
            }
        }
        /* scale by alpha */
        for (j = 0; j < nj; j++) {
            tmp[i * nj + j] *= alpha;
        }
    }

    /* D = beta * D + tmp * C */
    for (i = 0; i < ni; i++) {
        double *D_i = D + i * nl;
        /* scale D by beta */
        for (l = 0; l < nl; l++) {
            D_i[l] *= beta;
        }
        /* add tmp * C */
        for (j = 0; j < nj; j++) {
            double tmp_ij = tmp[i * nj + j];
            const double *C_j = C + j * nl;
            for (l = 0; l < nl; l++) {
                D_i[l] += tmp_ij * C_j[l];
            }
        }
    }
}
