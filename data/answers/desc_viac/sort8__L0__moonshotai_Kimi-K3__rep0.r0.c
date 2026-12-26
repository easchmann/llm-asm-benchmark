void sort8(long n, long *a)
{
    static const int NET[19][2] = {
        {0, 1}, {2, 3}, {4, 5}, {6, 7}, {0, 2}, {1, 3}, {4, 6}, {5, 7}, {1, 2}, {5, 6},
        {0, 4}, {3, 7}, {1, 5}, {2, 6}, {1, 4}, {3, 6}, {2, 4}, {3, 5}, {3, 4},
    };

    for (long g = 0; g < n; g += 8) {
        long *v = a + g;
        long v0 = v[0], v1 = v[1], v2 = v[2], v3 = v[3];
        long v4 = v[4], v5 = v[5], v6 = v[6], v7 = v[7];

        for (int c = 0; c < 19; c++) {
            int i = NET[c][0], j = NET[c][1];
            long x0 = i == 0 ? v0 : i == 1 ? v1 : i == 2 ? v2 : i == 3 ? v3 :
                      i == 4 ? v4 : i == 5 ? v5 : i == 6 ? v6 : v7;
            long x1 = j == 0 ? v0 : j == 1 ? v1 : j == 2 ? v2 : j == 3 ? v3 :
                      j == 4 ? v4 : j == 5 ? v5 : j == 6 ? v6 : v7;
            if (x0 > x1) {
                long t = x1;
                if (i == 0) v0 = t; else if (i == 1) v1 = t; else if (i == 2) v2 = t;
                else if (i == 3) v3 = t; else if (i == 4) v4 = t; else if (i == 5) v5 = t;
                else if (i == 6) v6 = t; else v7 = t;
                if (j == 0) v0 = x0; else if (j == 1) v1 = x0; else if (j == 2) v2 = x0;
                else if (j == 3) v3 = x0; else if (j == 4) v4 = x0; else if (j == 5) v5 = x0;
                else if (j == 6) v6 = x0; else v7 = x0;
            }
        }

        v[0] = v0; v[1] = v1; v[2] = v2; v[3] = v3;
        v[4] = v4; v[5] = v5; v[6] = v6; v[7] = v7;
    }
}
