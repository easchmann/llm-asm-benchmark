/* sorts each consecutive block of 8 elements in ascending order */

static void sort8_block(long *a)
{
    long t;

    /* Optimal 19-comparator sorting network for 8 elements. */
    /* Layer 1 */
    if (a[0] > a[1]) { t = a[0]; a[0] = a[1]; a[1] = t; }
    if (a[2] > a[3]) { t = a[2]; a[2] = a[3]; a[3] = t; }
    if (a[4] > a[5]) { t = a[4]; a[4] = a[5]; a[5] = t; }
    if (a[6] > a[7]) { t = a[6]; a[6] = a[7]; a[7] = t; }
    /* Layer 2 */
    if (a[0] > a[2]) { t = a[0]; a[0] = a[2]; a[2] = t; }
    if (a[1] > a[3]) { t = a[1]; a[1] = a[3]; a[3] = t; }
    if (a[4] > a[6]) { t = a[4]; a[4] = a[6]; a[6] = t; }
    if (a[5] > a[7]) { t = a[5]; a[5] = a[7]; a[7] = t; }
    /* Layer 3 */
    if (a[1] > a[2]) { t = a[1]; a[1] = a[2]; a[2] = t; }
    if (a[5] > a[6]) { t = a[5]; a[5] = a[6]; a[6] = t; }
    if (a[0] > a[4]) { t = a[0]; a[0] = a[4]; a[4] = t; }
    if (a[3] > a[7]) { t = a[3]; a[3] = a[7]; a[7] = t; }
    /* Layer 4 */
    if (a[1] > a[5]) { t = a[1]; a[1] = a[5]; a[5] = t; }
    if (a[2] > a[6]) { t = a[2]; a[2] = a[6]; a[6] = t; }
    /* Layer 5 */
    if (a[1] > a[4]) { t = a[1]; a[1] = a[4]; a[4] = t; }
    if (a[3] > a[6]) { t = a[3]; a[3] = a[6]; a[6] = t; }
    /* Layer 6 */
    if (a[2] > a[4]) { t = a[2]; a[2] = a[4]; a[4] = t; }
    if (a[3] > a[5]) { t = a[3]; a[3] = a[5]; a[5] = t; }
    /* Layer 7 */
    if (a[3] > a[4]) { t = a[3]; a[3] = a[4]; a[4] = t; }
}

void sort8(long n, long *a)
{
    long g;

    /* n is guaranteed to be a positive multiple of 8 */
    for (g = 0; g < n; g += 8) {
        sort8_block(a + g);
    }
}
