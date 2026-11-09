enum { DENS, VELX, VELY, VELZ, ENER, EINT };

void ref_spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt,
                    double dx, double c1, double c2, double c3, double smalldens,
                    double smalle)
{
    double r = dt / dx;
    for (long i = 0; i < n; i++) {
        const double *a = s0 + 6 * i, *fl = flux + 5 * i, *fr = flux + 5 * (i + 1);
        double *b = s + 6 * i;
        double u0[5] = { a[DENS], a[DENS] * a[VELX], a[DENS] * a[VELY], a[DENS] * a[VELZ],
                         a[DENS] * a[ENER] };
        double us[5] = { b[DENS], b[DENS] * b[VELX], b[DENS] * b[VELY], b[DENS] * b[VELZ],
                         b[DENS] * b[ENER] };
        double u[5];
        for (int v = 0; v < 5; v++)
            u[v] = c1 * u0[v] + c2 * us[v] + c3 * -(r * (fr[v] - fl[v]));
        double rho = u[0] > smalldens ? u[0] : smalldens;
        double vx = u[1] / rho, vy = u[2] / rho, vz = u[3] / rho;
        double e = u[4] / rho;
        e = smalle > e ? smalle : e;
        double ei = e - 0.5 * (vx * vx + vy * vy + vz * vz);
        b[DENS] = rho;
        b[VELX] = vx;
        b[VELY] = vy;
        b[VELZ] = vz;
        b[ENER] = e;
        b[EINT] = smalle > ei ? smalle : ei;
    }
}
