/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   for (i = 0; i < n; i++) {
 *       y[i] = 0.0;
 *       for (j = 0; j <= i; j++)
 *           y[i] += L[i*n + j] * x[j];
 *   }
 *
 * System V ABI:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Register use:
 *   r9  = i
 *   r10 = pointer to current row of L (&L[i*n])
 *   r11 = j
 *   xmm0 = accumulator (matches the sequential summation order exactly)
 *   xmm1 = temporary
 *
 * Only caller-saved registers are used, so no saves/restores are needed.
 * The per-row sums are accumulated strictly in increasing j order, giving
 * bit-identical results to the reference C loop.
 */
    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    xorl    %r9d, %r9d              /* i = 0 */
    movq    %rsi, %r10              /* r10 = &L[0*n] */

.Lrow_loop:
    cmpq    %rdi, %r9               /* i >= n ? */
    jge     .Lreturn

    vxorpd  %xmm0, %xmm0, %xmm0     /* acc = 0.0 */
    xorl    %r11d, %r11d            /* j = 0 */

.Lcol_loop:
    cmpq    %r9, %r11               /* j > i ? */
    jg      .Lcol_done
    vmovsd  (%r10,%r11,8), %xmm1    /* xmm1 = L[i*n + j] */
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1  /* *= x[j] */
    vaddsd  %xmm1, %xmm0, %xmm0     /* acc += */
    incq    %r11
    jmp     .Lcol_loop

.Lcol_done:
    vmovsd  %xmm0, (%rcx,%r9,8)     /* y[i] = acc */
    leaq    (%r10,%rdi,8), %r10     /* advance to next row: += n doubles */
    incq    %r9
    jmp     .Lrow_loop

.Lreturn:
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
