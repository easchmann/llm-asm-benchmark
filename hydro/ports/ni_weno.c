/* NewImpl WENO-Z face reconstruction on a 1D x pencil, with flattening,
 * extremum check and density/pressure floors.
 * q: 7 primitives per cell, variable fastest, cells -2..n+1 (q points at cell -2).
 * flat[i], i = 0..n-1.  qm/qp[7*i+v]: left/right face values of cell i. */
#define G 2
#define Q(i, v) q[7 * ((i) + G) + (v)]
enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

void ni_weno(long n, const double *q, const double *flat, double smalldens,
             double smallpres, double *qm, double *qp)
{
    for (long i = 0; i < n; i++) {
        double f = flat[i];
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
            qm[7 * i + v] = um;
            qp[7 * i + v] = up;
        }
        if (qm[7 * i + DENS] < smalldens) qm[7 * i + DENS] = smalldens;
        if (qm[7 * i + PRES] < smallpres) qm[7 * i + PRES] = smallpres;
        if (qp[7 * i + DENS] < smalldens) qp[7 * i + DENS] = smalldens;
        if (qp[7 * i + PRES] < smallpres) qp[7 * i + PRES] = smallpres;
    }
}
