/* NewImpl HLLC Riemann solver (HLLE in shocked faces when hybrid != 0) on a 1D x pencil.
 * qm, qp: left/right face states of cells -1..n, 7 primitives each, variable fastest
 *         (pointers at cell -1).  shock: flags of cells -1..n (pointer at cell -1).
 * flux[5*f+v], f = 0..n: face f lies between cells f-1 and f; its left state is
 * qp of cell f-1 and its right state is qm of cell f. */
#include <math.h>
enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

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

void ni_riemann(long n, const double *qm, const double *qp, const long *shock,
                long hybrid, double tiny, double *flux)
{
    for (long f = 0; f <= n; f++) {
        const double *L = qp + 7 * f, *R = qm + 7 * (f + 1);
        double *F = flux + 5 * f;
        double ul[5], ur[5], fl[5], fr[5], us[5];
        int v;

        double m = L[DENS] < R[DENS] ? L[DENS] : R[DENS];
        m = m < L[PRES] ? m : L[PRES];
        m = m < R[PRES] ? m : R[PRES];
        if (m < tiny) {
            for (v = 0; v < 5; v++) F[v] = 0.0;
            continue;
        }
        double al = sqrt(L[GAMC] * L[PRES] / L[DENS]), ar = sqrt(R[GAMC] * R[PRES] / R[DENS]);
        double sl = L[VELX] - al < R[VELX] - ar ? L[VELX] - al : R[VELX] - ar;
        double sr = L[VELX] + al > R[VELX] + ar ? L[VELX] + al : R[VELX] + ar;
        cons(L, ul);  cons(R, ur);
        phys(L, ul, fl);  phys(R, ur, fr);

        if (hybrid && (shock[f] || shock[f + 1])) {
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
}
