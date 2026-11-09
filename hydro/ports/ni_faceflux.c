/* NewImpl face fluxes on a 1D x pencil: flattening, WENO-Z reconstruction with floors,
 * HLLC/HLLE Riemann solver and artificial viscosity (NewImpl hy_getFaceFlux).
 * q: 7 primitives per cell (DENS VELX VELY VELZ PRES GAMC RHOE), variable fastest,
 *    cells -3..n+2 (q points at cell -3).
 * shock: flags of cells -1..n (pointer at cell -1).
 * flux[5*f+v], f = 0..n (MASS XMOM YMOM ZMOM ENER): face f lies between cells f-1 and f. */
#include <math.h>
#define G 3
#define Q(i, v) q[7 * ((i) + G) + (v)]
enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

static double flattening(const double *q, long i)
{
    double dp = Q(i + 1, PRES) - Q(i - 1, PRES);
    double dp2 = Q(i + 2, PRES) - Q(i - 2, PRES);
    dp = dp < 0 ? -dp : dp;
    dp2 = dp2 < 0 ? -dp2 : dp2;
    double b = dp / (dp2 > 1e-99 ? dp2 : 1e-99);
    double z = dp / (Q(i, GAMC) * Q(i, PRES));
    double a = (0.85 - b) / 0.10;
    a = a < 1.0 ? a : 1.0;
    a = a > 0.0 ? a : 0.0;
    double f = 1.0;
    if (Q(i + 1, VELX) < Q(i, VELX)) {
        double fz = (0.75 - z) / 0.50;
        fz = fz < 1.0 ? fz : 1.0;
        f = a > fz ? a : fz;
    }
    return f < 1.0 ? f : 1.0;
}

/* Left (qm) and right (qp) face states of cell i. */
static void reconstruct(const double *q, long i, double f, double smalldens,
                        double smallpres, double *qm, double *qp)
{
    for (int v = 0; v < 7; v++) {
        double s0 = Q(i - 2, v), s1 = Q(i - 1, v), s2 = Q(i, v);
        double s3 = Q(i + 1, v), s4 = Q(i + 2, v);
        double cp1 = (2 * s0 - 7 * s1 + 11 * s2) / 6.0;
        double cp2 = (-s1 + 5 * s2 + 2 * s3) / 6.0;
        double cp3 = (2 * s2 + 5 * s3 - s4) / 6.0;
        double cm1 = (-s0 + 5 * s1 + 2 * s2) / 6.0;
        double cm2 = (2 * s1 + 5 * s2 - s3) / 6.0;
        double cm3 = (11 * s2 - 7 * s3 + 2 * s4) / 6.0;
        double t, u, b1, b2, b3, tau, w1, w2, w3, sum, up, um;

        t = s0 - 2 * s1 + s2;  u = s0 - 4 * s1 + 3 * s2;
        b1 = 13.0 / 12 * (t * t) + 0.25 * (u * u);
        t = s1 - 2 * s2 + s3;  u = s1 - s3;
        b2 = 13.0 / 12 * (t * t) + 0.25 * (u * u);
        t = s2 - 2 * s3 + s4;  u = 3 * s2 - 4 * s3 + s4;
        b3 = 13.0 / 12 * (t * t) + 0.25 * (u * u);
        tau = b1 - b3;
        tau = tau < 0 ? -tau : tau;
        b1 = 1.0 + tau / (b1 + 1e-36);
        b2 = 1.0 + tau / (b2 + 1e-36);
        b3 = 1.0 + tau / (b3 + 1e-36);

        w1 = 0.1 * b1;  w2 = 0.6 * b2;  w3 = 0.3 * b3;
        sum = w1 + w2 + w3;
        up = w1 / sum * cp1 + w2 / sum * cp2 + w3 / sum * cp3;
        w1 = 0.3 * b1;  w2 = 0.6 * b2;  w3 = 0.1 * b3;
        sum = w1 + w2 + w3;
        um = w1 / sum * cm1 + w2 / sum * cm2 + w3 / sum * cm3;

        um = f * um + (1.0 - f) * s2;
        up = f * up + (1.0 - f) * s2;
        if ((up - s2) * (s2 - um) <= 0.0) {
            um = s2;
            up = s2;
        }
        qm[v] = um;
        qp[v] = up;
    }
    if (qm[DENS] < smalldens) qm[DENS] = smalldens;
    if (qm[PRES] < smallpres) qm[PRES] = smallpres;
    if (qp[DENS] < smalldens) qp[DENS] = smalldens;
    if (qp[PRES] < smallpres) qp[PRES] = smallpres;
}

static void cons(const double *q, double *u)
{
    u[0] = q[DENS];
    u[1] = q[DENS] * q[VELX];
    u[2] = q[DENS] * q[VELY];
    u[3] = q[DENS] * q[VELZ];
    u[4] = 0.5 * q[DENS] * (q[VELX] * q[VELX] + q[VELY] * q[VELY] + q[VELZ] * q[VELZ])
         + q[RHOE];
}

static void phys(const double *q, const double *u, double *f)
{
    double un = q[VELX];
    for (int v = 0; v < 5; v++) f[v] = u[v] * un;
    f[1] = f[1] + q[PRES];
    f[4] = (u[4] + q[PRES]) * un;
}

static void star(const double *q, const double *u, double bound, double contact,
                 double pstar, double *us)
{
    double un = q[VELX], numer = bound - un, denom = bound - contact;
    us[0] = q[DENS] * numer / denom;
    us[2] = u[2] * numer / denom;
    us[3] = u[3] * numer / denom;
    us[1] = us[0] * contact;
    us[4] = (u[4] * numer + pstar * contact - q[PRES] * un) / denom;
}

static void riemann(const double *L, const double *R, int hll, double tiny, double *F)
{
    double ul[5], ur[5], fl[5], fr[5], us[5];
    int v;

    double m = L[DENS] < R[DENS] ? L[DENS] : R[DENS];
    m = m < L[PRES] ? m : L[PRES];
    m = m < R[PRES] ? m : R[PRES];
    if (m < tiny) {
        for (v = 0; v < 5; v++) F[v] = 0.0;
        return;
    }
    double al = sqrt(L[GAMC] * L[PRES] / L[DENS]), ar = sqrt(R[GAMC] * R[PRES] / R[DENS]);
    double sl = L[VELX] - al < R[VELX] - ar ? L[VELX] - al : R[VELX] - ar;
    double sr = L[VELX] + al > R[VELX] + ar ? L[VELX] + al : R[VELX] + ar;
    cons(L, ul);  cons(R, ur);
    phys(L, ul, fl);  phys(R, ur, fr);

    if (hll) {
        if (sl > 0.0) {
            for (v = 0; v < 5; v++) F[v] = fl[v];
        } else if (sr < 0.0) {
            for (v = 0; v < 5; v++) F[v] = fr[v];
        } else {
            for (v = 0; v < 5; v++)
                F[v] = (sr * fl[v] - sl * fr[v] + sr * sl * (ur[v] - ul[v])) / (sr - sl);
        }
    } else if (sl >= 0.0) {
        for (v = 0; v < 5; v++) F[v] = fl[v];
    } else if (sr < 0.0) {
        for (v = 0; v < 5; v++) F[v] = fr[v];
    } else {
        double lm = L[DENS] * (sl - L[VELX]), rm = R[DENS] * (sr - R[VELX]);
        double contact = (rm * R[VELX] - lm * L[VELX] + L[PRES] - R[PRES]) / (rm - lm);
        double pstar = lm * (contact - L[VELX]) + L[PRES];
        if (contact >= 0.0) {
            star(L, ul, sl, contact, pstar, us);
            for (v = 0; v < 5; v++) F[v] = fl[v] + sl * (us[v] - ul[v]);
        } else {
            star(R, ur, sr, contact, pstar, us);
            for (v = 0; v < 5; v++) F[v] = fr[v] + sr * (us[v] - ur[v]);
        }
    }
}

void ni_faceflux(long n, const double *q, const long *shock, long hybrid, double tiny,
                 double smalldens, double smallpres, double cvisc, double *flux)
{
    double prevp[7], qm[7], qp[7];
    for (long c = -1; c <= n; c++) {
        reconstruct(q, c, flattening(q, c), smalldens, smallpres, qm, qp);
        if (c >= 0) {
            double *F = flux + 5 * c;
            riemann(prevp, qm, hybrid && (shock[c] || shock[c + 1]), tiny, F);
            if (cvisc != 0.0) {
                const double *a = &Q(c - 1, 0), *b = &Q(c, 0);
                double d = a[VELX] - b[VELX];
                double nu = cvisc * (d > 0.0 ? d : 0.0);
                double ua[5], ub[5];
                cons(a, ua);
                cons(b, ub);
                for (int v = 0; v < 5; v++) F[v] = F[v] + nu * (ua[v] - ub[v]);
            }
        }
        for (int v = 0; v < 7; v++) prevp[v] = qp[v];
    }
}
