/* Spark WENO-Z face reconstruction on a 1D x pencil, with flattening,
 * extremum check and density/pressure floors.
 * q: 7 primitives per cell, variable fastest, cells -2..n+1 (q points at cell -2).
 * flat[i], i = 0..n-1.  qm/qp[7*i+v]: left/right face values of cell i. */
#define G 2
#define Q(i, v) q[7 * ((i) + G) + (v)]
enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

void spark_weno(long n, const double *q, const double *flat, double smalldens,
                double smallpres, double *qm, double *qp)
{
    for (long i = 0; i < n; i++) {
        double f = flat[i];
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
            qp[7 * i + v] = up;
            qm[7 * i + v] = um;
        }
        if (qp[7 * i + DENS] < smalldens) qp[7 * i + DENS] = smalldens;
        if (qp[7 * i + PRES] < smallpres) qp[7 * i + PRES] = smallpres;
        if (qm[7 * i + DENS] < smalldens) qm[7 * i + DENS] = smalldens;
        if (qm[7 * i + PRES] < smallpres) qm[7 * i + PRES] = smallpres;
    }
}
