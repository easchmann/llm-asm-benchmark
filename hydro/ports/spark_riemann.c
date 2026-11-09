/* Spark HLLC Riemann solver (HLLE in shocked faces when hybrid != 0) on a 1D x pencil.
 * qm, qp: left/right face states of cells -1..n, 7 primitives each, variable fastest
 *         (pointers at cell -1).  shock: flags of cells -1..n (pointer at cell -1).
 * flux[5*f+v], f = 0..n: face f lies between cells f-1 and f; its left state is
 * qp of cell f-1 and its right state is qm of cell f. */
#include <math.h>
enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
                   long hybrid, double tiny, double *flux)
{
    for (long f = 0; f <= n; f++) {
        const double *L = qp + 7 * f, *R = qm + 7 * (f + 1);
        double *F = flux + 5 * f;
        double rL = L[DENS], uL = L[VELX], pL = L[PRES];
        double rR = R[DENS], uR = R[VELX], pR = R[PRES];
        double UL[5], UR[5], FL[5], FR[5];
        int v;

        if ((rL < tiny && rL > 0) || (rR < tiny && rR > 0) ||
            (pL < tiny && pL > 0) || (pR < tiny && pR > 0)) {
            for (v = 0; v < 5; v++) F[v] = 0.0;
            continue;
        }
        double cL = sqrt(L[GAMC] * pL / rL), cR = sqrt(R[GAMC] * pR / rR);
        double SL = uL - cL < uR - cR ? uL - cL : uR - cR;
        double SR = uL + cL > uR + cR ? uL + cL : uR + cR;

        double u2L = L[VELX] * L[VELX] + L[VELY] * L[VELY] + L[VELZ] * L[VELZ];
        double u2R = R[VELX] * R[VELX] + R[VELY] * R[VELY] + R[VELZ] * R[VELZ];
        UL[0] = rL;  UL[1] = rL * L[VELX];  UL[2] = rL * L[VELY];  UL[3] = rL * L[VELZ];
        UL[4] = 0.5 * rL * u2L + L[RHOE];
        UR[0] = rR;  UR[1] = rR * R[VELX];  UR[2] = rR * R[VELY];  UR[3] = rR * R[VELZ];
        UR[4] = 0.5 * rR * u2R + R[RHOE];
        FL[0] = rL * uL;  FL[1] = FL[0] * uL + pL;  FL[2] = FL[0] * L[VELY];
        FL[3] = FL[0] * L[VELZ];  FL[4] = (UL[4] + pL) * uL;
        FR[0] = rR * uR;  FR[1] = FR[0] * uR + pR;  FR[2] = FR[0] * R[VELY];
        FR[3] = FR[0] * R[VELZ];  FR[4] = (UR[4] + pR) * uR;

        if (hybrid && (shock[f] || shock[f + 1])) {
            if (SL > 0.0) {
                for (v = 0; v < 5; v++) F[v] = FL[v];
            } else if (SR < 0.0) {
                for (v = 0; v < 5; v++) F[v] = FR[v];
            } else {
                for (v = 0; v < 5; v++)
                    F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL);
            }
            continue;
        }
        if (SL >= 0.0) {
            for (v = 0; v < 5; v++) F[v] = FL[v];
            continue;
        }
        double qs = (rR * uR * (SR - uR) - rL * uL * (SL - uL) + pL - pR)
                  / (rR * (SR - uR) - rL * (SL - uL));
        double nL = SL - uL, dL = SL - qs, nR = SR - uR, dR = SR - qs;
        double ps = rL * nL * (qs - uL) + pL;
        double S, US[5];
        const double *U, *FF;
        if (qs >= 0.0) {
            S = SL;  U = UL;  FF = FL;
            US[0] = UL[0] * nL / dL;
            US[1] = US[0] * qs;
            US[2] = UL[2] * nL / dL;
            US[3] = UL[3] * nL / dL;
            US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL;
        } else if (SR >= 0.0) {
            S = SR;  U = UR;  FF = FR;
            US[0] = UR[0] * nR / dR;
            US[1] = US[0] * qs;
            US[2] = UR[2] * nR / dR;
            US[3] = UR[3] * nR / dR;
            US[4] = UR[4] * nR / dR + (ps * qs - pR * uR) / dR;
        } else {
            for (v = 0; v < 5; v++) F[v] = FR[v];
            continue;
        }
        for (v = 0; v < 5; v++) F[v] = FF[v] + S * (US[v] - U[v]);
    }
}
