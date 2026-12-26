/* void gesummv(long n, double alpha, double beta, const double *A,
 *              const double *B, double *tmp, const double *x, double *y)
 *
 * System V AMD64 arguments:
 *   rdi  = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi  = A
 *   rdx  = B
 *   rcx  = tmp
 *   r8   = x
 *   r9   = y
 *
 * for (long i = 0; i < n; i++) {
 *     tmp[i] = 0.0;
 *     y[i]   = 0.0;
 *     for (long j = 0; j < n; j++) {
 *         tmp[i] = A[i*n+j] * x[j] + tmp[i];
 *         y[i]   = B[i*n+j] * x[j] + y[i];
 *     }
 *     y[i] = alpha * tmp[i] + beta * y[i];
 * }
 *
 * The loops below keep the exact same operation order as the C code
 * (mulsd then addsd, accumulated left to right), so results are
 * bit-identical to the scalar reference.
 */

    .text
    .p2align 4
    .globl gesummv
    .type  gesummv, @function
gesummv:
    lea     rax, [rdi*8]            /* rax = n * sizeof(double)        */
    xor     r10d, r10d              /* i = 0                           */
    test    rdi, rdi
    jle     .Ldone                  /* guard (n >= 1 guaranteed)       */

    .p2align 4
.Lrow_loop:
    xorps   xmm2, xmm2              /* sumT = 0.0                      */
    xorps   xmm3, xmm3              /* sumY = 0.0                      */
    xor     r11d, r11d              /* j = 0                           */

    .p2align 4
.Linner_loop:
    movsd   xmm4, [r8 + r11*8]      /* x[j]                            */
    movsd   xmm5, [rsi + r11*8]     /* A[i][j]                         */
    mulsd   xmm5, xmm4              /* A[i][j] * x[j]                  */
    addsd   xmm2, xmm5              /* sumT += ...                     */

    movsd   xmm5, [rdx + r11*8]     /* B[i][j]                         */
    mulsd   xmm5, xmm4              /* B[i][j] * x[j]                  */
    addsd   xmm3, xmm5              /* sumY += ...                     */

    inc     r11
    cmp     r11, rdi
    jl      .Linner_loop

    /* Store tmp[i] = sumT (kept for spec fidelity; value also reused). */
    movsd   [rcx], xmm2

    /* y[i] = alpha * tmp[i] + beta * y[i]                                */
    movsd   xmm5, xmm0
    mulsd   xmm5, xmm2              /* alpha * tmp[i]                  */
    movsd   xmm6, xmm1
    mulsd   xmm6, xmm3              /* beta * y_partial                */
    addsd   xmm5, xmm6
    movsd   [r9], xmm5              /* y[i]                            */

    /* Advance to next row / next output elements.                        */
    add     rsi, rax                /* A row pointer   += n*8          */
    add     rdx, rax                /* B row pointer   += n*8          */
    add     rcx, 8                  /* tmp++                           */
    add     r9, 8                   /* y++                             */
    inc     r10
    cmp     r10, rdi
    jl      .Lrow_loop

.Ldone:
    ret
    .size gesummv, . - gesummv
