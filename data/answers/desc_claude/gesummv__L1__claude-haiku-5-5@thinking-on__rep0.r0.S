/* void gesummv(long n, double alpha, double beta, const double *A,
 *              const double *B, double *tmp, const double *x, double *y)
 *
 * System V AMD64 argument registers:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
 *   rcx = tmp, r8 = x, r9 = y
 *
 * Register use inside the loops:
 *   rsi  current row of A (advanced by n*8 each row)
 *   rdx  current row of B (advanced by n*8 each row)
 *   r10  i (row index)
 *   r11  j (column index)
 *   rax  n rounded down to an even value (vector loop bound)
 *   xmm2 packed partial sums for tmp[i]
 *   xmm3 packed partial sums for y[i] (B part)
 *
 * Only SSE2 instructions are used. No calls are made and no
 * callee-saved registers are touched.
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    xor     %r10, %r10              /* i = 0 */
    mov     %rdi, %rax
    and     $-2, %rax               /* rax = n & ~1 */

.Lrow_loop:
    cmp     %rdi, %r10              /* if i >= n, done */
    jge     .Ldone

    pxor    %xmm2, %xmm2            /* acc for tmp[i] */
    pxor    %xmm3, %xmm3            /* acc for B row part */
    xor     %r11, %r11              /* j = 0 */

    /* Vectorized inner loop: two columns per iteration */
.Lvec_loop:
    cmp     %rax, %r11
    jge     .Lvec_done
    movupd  (%r8,%r11,8), %xmm4     /* x[j], x[j+1] */
    movupd  (%rsi,%r11,8), %xmm5    /* A[i][j], A[i][j+1] */
    mulpd   %xmm4, %xmm5
    addpd   %xmm5, %xmm2
    movupd  (%rdx,%r11,8), %xmm6    /* B[i][j], B[i][j+1] */
    mulpd   %xmm4, %xmm6
    addpd   %xmm6, %xmm3
    add     $2, %r11
    jmp     .Lvec_loop

.Lvec_done:
    /* Scalar tail for odd n (at most one element) */
    cmp     %rdi, %r11
    jge     .Lrow_reduce
    movsd   (%r8,%r11,8), %xmm4     /* x[j] */
    movsd   (%rsi,%r11,8), %xmm5    /* A[i][j] */
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    movsd   (%rdx,%r11,8), %xmm6    /* B[i][j] */
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3
    inc     %r11

.Lrow_reduce:
    /* Horizontal add of xmm2 -> low lane */
    movapd  %xmm2, %xmm7
    unpckhpd %xmm7, %xmm7
    addsd   %xmm7, %xmm2            /* xmm2[0] = tmp value */

    /* Horizontal add of xmm3 -> low lane */
    movapd  %xmm3, %xmm7
    unpckhpd %xmm7, %xmm7
    addsd   %xmm7, %xmm3            /* xmm3[0] = B*x value */

    movsd   %xmm2, (%rcx,%r10,8)   /* tmp[i] = A*x */

    mulsd   %xmm0, %xmm2            /* alpha * tmp[i] */
    mulsd   %xmm1, %xmm3            /* beta  * (B*x)  */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%r10,8)    /* y[i] = alpha*tmp[i] + beta*y[i] */

    /* Advance row pointers by n*8 bytes */
    lea     (%rsi,%rdi,8), %rsi
    lea     (%rdx,%rdi,8), %rdx

    inc     %r10
    jmp     .Lrow_loop

.Ldone:
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
