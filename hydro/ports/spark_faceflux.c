/* Spark face fluxes on a 1D x pencil: flattening, WENO-Z reconstruction with floors,
 * HLLC/HLLE Riemann solver and artificial viscosity (Spark hy_rk_getFaceFlux).
 * q: 7 primitives per cell (DENS VELX VELY VELZ PRES GAMC RHOE), variable fastest,
 *    cells -4..n+3 (q points at cell -4).
 * shock: flags of cells -1..n (pointer at cell -1).
 * flux[5*f+v], f = 0..n (MASS XMOM YMOM ZMOM ENER): face f lies between cells f-1 and f. */
#include <math.h>
#define G 4
#define Q(i, v) q[7 * ((i) + G) + (v)]
enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

static double flattening(const double *q, long i)
{
    double m = 1.0;
    for (long ii = i - 1; ii <= i + 1; ii++) {
        double dp = Q(ii + 1, PRES) - Q(ii - 1, PRES);
        double dp2 = Q(ii + 2, PRES) - Q(ii - 2, PRES);
        double ad = dp < 0 ? -dp : dp, ad2 = dp2 < 0 ? -dp2 : dp2;
        double beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99);
        double z = ad / (Q(ii, GAMC) * Q(ii, PRES));
        double f = (0.85 - beta) / (0.85 - 0.75);
        f = f < 1.0 ? f : 1.0;
        f = f > 0.0 ? f : 0.0;
        if (Q(ii + 1, VELX) < Q(ii - 1, VELX)) {
            double fz = (0.75 - z) / (0.75 - 0.25);
            fz = fz < 1.0 ? fz : 1.0;
            f = f > fz ? f : fz;
        } else {
            f = 1.0;
        }
        m = m < f ? m : f;
    }
    return m;
}

/* Left (qm) and right (qp) face states of cell i. */
static void reconstruct(const double *q, long i, double f, double smalldens,
                        double smallpres, double *qm, double *qp)
{
    for (int v = 0; v < 7; v++) {
        double s0 = Q(i - 2, v), s1 = Q(i - 1, v), s2 = Q(i, v);
        double s3 = Q(i + 1, v), s4 = Q(i + 2, v);
        double t, u, b1, b2, b3, tau, a1, a2, a3, inv, up, um;

        t = s0 - 2.0 * s1 + s2;  u = s0 - 4.0 * s1 + 3.0 * s2;
        b1 = 13.0 / 12.0 * (t * t) + 0.25 * (u * u);
        t = s1 - 2.0 * s2 + s3;  u = s1 - s3;
        b2 = 13.0 / 12.0 * (t * t) + 0.25 * (u * u);
        t = s2 - 2.0 * s3 + s4;  u = 3.0 * s2 - 4.0 * s3 + s4;
        b3 = 13.0 / 12.0 * (t * t) + 0.25 * (u * u);
        tau = b1 - b3;
        tau = tau < 0 ? -tau : tau;
        b1 = 1.0 + tau / (b1 + 1e-36);
        b2 = 1.0 + tau / (b2 + 1e-36);
        b3 = 1.0 + tau / (b3 + 1e-36);

        a1 = 0.1 * b1;  a2 = 0.6 * b2;  a3 = 0.3 * b3;
        inv = 1.0 / (a1 + a2 + a3);
        up = inv * a1 * (2.0 / 6.0 * s0 + -7.0 / 6.0 * s1 + 11.0 / 6.0 * s2)
           + inv * a2 * (-1.0 / 6.0 * s1 + 5.0 / 6.0 * s2 + 2.0 / 6.0 * s3)
           + inv * a3 * (2.0 / 6.0 * s2 + 5.0 / 6.0 * s3 + -1.0 / 6.0 * s4);
        up = f * up + (1.0 - f) * s2;

        a1 = 0.3 * b1;  a2 = 0.6 * b2;  a3 = 0.1 * b3;
        inv = 1.0 / (a1 + a2 + a3);
        um = inv * a1 * (-1.0 / 6.0 * s0 + 5.0 / 6.0 * s1 + 2.0 / 6.0 * s2)
           + inv * a2 * (2.0 / 6.0 * s1 + 5.0 / 6.0 * s2 + -1.0 / 6.0 * s3)
           + inv * a3 * (11.0 / 6.0 * s2 + -7.0 / 6.0 * s3 + 2.0 / 6.0 * s4);
        um = f * um + (1.0 - f) * s2;

        if ((up - s2) * (s2 - um) <= 0.0) {
            up = s2;
            um = s2;
        }
        qp[v] = up;
        qm[v] = um;
    }
    if (qp[DENS] < smalldens) qp[DENS] = smalldens;
    if (qp[PRES] < smallpres) qp[PRES] = smallpres;
    if (qm[DENS] < smalldens) qm[DENS] = smalldens;
    if (qm[PRES] < smallpres) qm[PRES] = smallpres;
}

static void riemann(const double *L, const double *R, int hll, double tiny, double *F)
{
    double rL = L[DENS], uL = L[VELX], pL = L[PRES];
    double rR = R[DENS], uR = R[VELX], pR = R[PRES];
    double UL[5], UR[5], FL[5], FR[5];
    int v;

    if ((rL < tiny && rL > 0) || (rR < tiny && rR > 0) ||
        (pL < tiny && pL > 0) || (pR < tiny && pR > 0)) {
        for (v = 0; v < 5; v++) F[v] = 0.0;
        return;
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

    if (hll) {
        if (SL > 0.0) {
            for (v = 0; v < 5; v++) F[v] = FL[v];
        } else if (SR < 0.0) {
            for (v = 0; v < 5; v++) F[v] = FR[v];
        } else {
            for (v = 0; v < 5; v++)
                F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL);
        }
        return;
    }
    if (SL >= 0.0) {
        for (v = 0; v < 5; v++) F[v] = FL[v];
        return;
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
        return;
    }
    for (v = 0; v < 5; v++) F[v] = FF[v] + S * (US[v] - U[v]);
}

void spark_faceflux(long n, const double *q, const long *shock, long hybrid, double tiny,
                    double smalldens, double smallpres, double cvisc, double *flux)
{
    double prevp[7], qm[7], qp[7];
    for (long c = -1; c <= n; c++) {
        reconstruct(q, c, flattening(q, c), smalldens, smallpres, qm, qp);
        if (c >= 0) {
            const double *a = &Q(c - 1, 0), *b = &Q(c, 0);
            double *F = flux + 5 * c;
            riemann(prevp, qm, hybrid && (shock[c] || shock[c + 1]), tiny, F);
            double d = -(b[VELX] - a[VELX]);
            double avisc = cvisc * (d > 0.0 ? d : 0.0);
            double ea = a[DENS] * 0.5 * (a[VELX] * a[VELX] + a[VELY] * a[VELY] + a[VELZ] * a[VELZ])
                      + a[RHOE];
            double eb = b[DENS] * 0.5 * (b[VELX] * b[VELX] + b[VELY] * b[VELY] + b[VELZ] * b[VELZ])
                      + b[RHOE];
            F[0] = F[0] + avisc * (a[DENS] - b[DENS]);
            F[1] = F[1] + avisc * (a[DENS] * a[VELX] - b[DENS] * b[VELX]);
            F[2] = F[2] + avisc * (a[DENS] * a[VELY] - b[DENS] * b[VELY]);
            F[3] = F[3] + avisc * (a[DENS] * a[VELZ] - b[DENS] * b[VELZ]);
            F[4] = F[4] + avisc * (ea - eb);
        }
        for (int v = 0; v < 7; v++) prevp[v] = qp[v];
    }
}
