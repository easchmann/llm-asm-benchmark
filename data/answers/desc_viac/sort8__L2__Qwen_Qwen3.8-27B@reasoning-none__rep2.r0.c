void sort8(long n, long *a) {
    for (long g = 0; g < n / 8; g++) {
        long base = 8 * g;
        long x0 = a[base + 0];
        long x1 = a[base + 1];
        long x2 = a[base + 2];
        long x3 = a[base + 3];
        long x4 = a[base + 4];
        long x5 = a[base + 5];
        long x6 = a[base + 6];
        long x7 = a[base + 7];

        // Sort 8 elements using a sorting network.
        // Compare-exchange pairs:
        // (0,1) (2,3) (4,5) (6,7)
        if (x0 > x1) { long t = x0; x0 = x1; x1 = t; }
        if (x2 > x3) { long t = x2; x2 = x3; x3 = t; }
        if (x4 > x5) { long t = x4; x4 = x5; x5 = t; }
        if (x6 > x7) { long t = x6; x6 = x7; x7 = t; }

        // (0,2) (1,3) (4,6) (5,7)
        if (x0 > x2) { long t = x0; x0 = x2; x2 = t; }
        if (x1 > x3) { long t = x1; x1 = x3; x3 = t; }
        if (x4 > x6) { long t = x4; x4 = x6; x6 = t; }
        if (x5 > x7) { long t = x5; x5 = x7; x7 = t; }

        // (0,4) (1,5) (2,6) (3,7)
        if (x0 > x4) { long t = x0; x0 = x4; x4 = t; }
        if (x1 > x5) { long t = x1; x1 = x5; x5 = t; }
        if (x2 > x6) { long t = x2; x2 = x6; x6 = t; }
        if (x3 > x7) { long t = x3; x3 = x7; x7 = t; }

        // (0,2) (1,3) (4,6) (5,7)
        if (x0 > x2) { long t = x0; x0 = x2; x2 = t; }
        if (x1 > x3) { long t = x1; x1 = x3; x3 = t; }
        if (x4 > x6) { long t = x4; x4 = x6; x6 = t; }
        if (x5 > x7) { long t = x5; x5 = x7; x7 = t; }

        // (0,1) (2,3) (4,5) (6,7)
        if (x0 > x1) { long t = x0; x0 = x1; x1 = t; }
        if (x2 > x3) { long t = x2; x2 = x3; x3 = t; }
        if (x4 > x5) { long t = x4; x4 = x5; x5 = t; }
        if (x6 > x7) { long t = x6; x6 = x7; x7 = t; }

        // (2,4) (3,5)
        if (x2 > x4) { long t = x2; x2 = x4; x4 = t; }
        if (x3 > x5) { long t = x3; x3 = x5; x5 = t; }

        // (2,3)
        if (x2 > x3) { long t = x2; x2 = x3; x3 = t; }

        a[base + 0] = x0;
        a[base + 1] = x1;
        a[base + 2] = x2;
        a[base + 3] = x3;
        a[base + 4] = x4;
        a[base + 5] = x5;
        a[base + 6] = x6;
        a[base + 7] = x7;
    }
}
