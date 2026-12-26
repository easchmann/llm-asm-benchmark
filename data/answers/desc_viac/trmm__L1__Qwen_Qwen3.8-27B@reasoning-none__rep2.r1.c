void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /*
     * The specification says:
     * for each row i of B, in increasing order:
     *     for each column j of B:
     *         B[i][j] <- alpha * (B[i][j] + sum over k from i+1 to m-1 of A[k][i] * B[k][j])
     *
     * This is a backward substitution: row i depends on rows i+1..m-1.
     * To compute B[i][j] correctly, we need B[k][j] for k > i to already be
     * updated. Therefore, we must process rows from bottom (i = m-1) to top
     * (i = 0), NOT in increasing order of i.
     *
     * Wait, let me re-read: "for each row i of B, in increasing order". That's
     * confusing. If we process in increasing order (i=0,1,...,m-1), then when
     * we compute B[0][j], we need B[k][j] for k=1..m-1, which have NOT been
     * updated yet (they still hold their original values). But the formula says
     * to use B[k][j] — the current value of B[k][j] at the time of computation.
     *
     * Let me think about this differently. The operation is:
     * B_new[i][j] = alpha * (B_old[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B_???[k][j])
     *
     * The key question is: is B[k][j] the old value or the new value?
     *
     * Since A is unit lower triangular and we're doing a left-multiply style
     * operation, this looks like it's computing B_new = alpha * (L * B_old)
     * where L is the lower triangular matrix with 1s on diagonal and A[k][i]
     * for k > i.
     *
     * For L * B: (LB)[i][j] = sum_{k=i}^{m-1} L[k][i] * B[k][j]
     *            = L[i][i]*B[i][j] + sum_{k=i+1}^{m-1} L[k][i]*B[k][j]
     *            = B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j]
     *
     * So B_new = alpha * L * B_old. Here B[k][j] on the right side refers to
     * the ORIGINAL B, not the updated one. So we need to use the original values.
     *
     * But the problem says "B is input and output: it is overwritten with the result."
     * This suggests in-place. If we process in increasing order i=0,1,...,m-1,
     * then when computing row i, rows i+1..m-1 still have their original values
     * (since we haven't touched them yet). So that works!
     *
     * Wait, no. If we process i=0 first, we overwrite B[0][j]. Then when we get
     * to i=1, we need B[k][j] for k=2..m-1, which are still original. That's fine.
     * When we get to i=m-1, we need no other rows. So processing in increasing
     * order i=0,1,...,m-1 works because at step i, all rows k>i are untouched.
     *
     * My previous code processed from i=m-1 down to i=0. That means when computing
     * i=m-1, no problem. Then i=m-2, we need B[m-1][j] which has already been
     * overwritten. That's wrong!
     *
     * So the fix is to process in increasing order: i = 0, 1, ..., m-1.
     */
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = 0.0;
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * (B[i * n + j] + sum);
        }
    }
}
