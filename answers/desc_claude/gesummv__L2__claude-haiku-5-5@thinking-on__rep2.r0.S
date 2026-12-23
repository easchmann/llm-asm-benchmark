/* void gesummv(long n, double alpha, double beta, const double *A,
 *              const double *B, double *tmp, const double *x, double *y)
 *
 * For each row i:
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 *
 * Register use:
 *   rdi = n, xmm0 = alpha, xmm1 = beta
 *   rsi = current row of A (advanced per row)
 *   rdx = current row of B (advanced per row)
 *   rcx = &tmp[i]          r9 = &y[i]
 *   r8  = x (fixed)        r10 = i
 *   r11 = j (inner index)  r13 = n & ~1 (vectorized bound)
 *   rbp = row stride in bytes (n*8)
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    push    %rbp
    push    %r13

    mov     %rdi, %rbp
    shl     $3, %rbp                /* rbp = n * 8 (row stride) */
    mov     %rdi, %r13
    and     $-2, %r13               /* r13 = n rounded down to even */

    test    %rdi, %rdi
    jz      .Lret

    xor     %r10d, %r10d            /* i = 0 */

.Lrow:
    pxor    %xmm2, %xmm2            /* packed accumulator for A*x */
    pxor    %xmm3, %xmm3            /* packed accumulator for B*x */
    xor     %r11d, %r11d            /* j = 0 */

    cmp     %r13, %r11
    jae     .Ltail

.Linner:
    movupd  (%r8,%r11,8), %xmm4     /* x[j], x[j+1] */

    movupd  (%rsi,%r11,8), %xmm5    /* A[i][j], A[i][j+1] */
    mulpd   %xmm4, %xmm5
    addpd   %xmm5, %xmm2

    movupd  (%rdx,%r11,8), %xmm6    /* B[i][j], B[i][j+1] */
    mulpd   %xmm4, %xmm6
    addpd   %xmm6, %xmm3

    add     $2, %r11
    cmp     %r13, %r11
    jb      .Linner

.Ltail:
    cmp     %rdi, %r11
    jae     .Lreduce

    /* one remaining element when n is odd */
    movsd   (%r8,%r11,8), %xmm4
    movsd   (%rsi,%r11,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2

    movsd   (%rdx,%r11,8), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3

.Lreduce:
    /* horizontal add of the two lanes of each accumulator */
    movapd  %xmm2, %xmm5
    unpckhpd %xmm5, %xmm5
    addsd   %xmm5, %xmm2            /* xmm2 = t = (A x)[i] */

    movapd  %xmm3, %xmm6
    unpckhpd %xmm6, %xmm6
    addsd   %xmm6, %xmm3            /* xmm3 = (B x)[i] */

    movsd   %xmm2, (%rcx)           /* tmp[i] = t */

    mulsd   %xmm0, %xmm2            /* alpha * t */
    mulsd   %xmm1, %xmm3            /* beta * (B x)[i] */
    addsd   %xmm3, %xmm2            /* y[i] */
    movsd   %xmm2, (%r9)

    /* advance to next row */
    add     %rbp, %rsi
    add     %rbp, %rdx
    add     $8, %rcx
    add     $8, %r9
    add     $1, %r10
    cmp     %rdi, %r10
    jb      .Lrow

.Lret:
    pop     %r13
    pop     %rbp
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
