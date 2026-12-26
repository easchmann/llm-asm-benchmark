/* call-id: 398941 */
void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k, l, m;
    const double *Bk, *Dm, *Fj;
    double *Ei, *Fi, *Gi;
    double aik, cim, eij;

    /* E = A * B : (ni x nk) * (nk x nj) -> ni x nj */
    for (i = 0; i < ni; i++) {
        Ei = E + i * nj;
        for (j = 0; j < nj; j++)
            Ei[j] = 0.0;
        for (k = 0; k < nk; k++) {
            aik = A[i * nk + k];
            Bk = B + k * nj;
            for (j = 0; j < nj; j++)
                Ei[j] += aik * Bk[j];
        }
    }

    /* F = C * D : (nj x nm) * (nm x nl) -> nj x nl */
    for (i = 0; i < nj; i++) {
        Fi = F + i * nl;
        for (l = 0; l < nl; l++)
            Fi[l] = 0.0;
        for (m = 0; m < nm; m++) {
            cim = C[i * nm + m];
            Dm = D + m * nl;
            for (l = 0; l < nl; l++)
                Fi[l] += cim * Dm[l];
        }
    }

    /* G = E * F : (ni x nj) * (nj x nl) -> ni x nl */
    for (i = 0; i < ni; i++) {
        Gi = G + i * nl;
        for (l = 0; l < nl; l++)
            Gi[l] = 0.0;
        for (j = 0; j < nj; j++) {
            eij = E[i * nj + j];
            Fj = F + j * nl;
            for (l = 0; l < nl; l++)
                Gi[l] += eij * Fj[l];
        }
    }
}
