/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n = %rdi   alpha = %xmm0   beta = %xmm1
 *   A = %rsi   B = %rdx        tmp = %rcx
 *   x = %r8    y = %r9
 *
 * A and B are n x n, row major.  Inner (j) loop is vectorised over 8
 * consecutive columns at a time (2 x 4 doubles), with a scalar epilogue
 * for n % 8 elements.
 *
 * Register use during the i loop:
 *   %rdi  = number of rows left
 *   %rsi  = running pointer into row i of A
 *   %rdx  = running pointer into row i of B
 *   %rcx  = running pointer into tmp (= &tmp[i])
 *   %r8   = base of x
 *   %r9   = running pointer into y (= &y[i])
 *   %r10  = 8*n  (byte stride of one matrix row)
 *   %r11  = running pointer into x
 *   %rax  = inner loop counter
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    test    %rdi, %rdi
    jle     .Lret

    lea     (,%rdi,8), %r10          /* r10 = 8*n (row byte stride) */

    /* ---------------- row loop ---------------- */
.Lrow:
    vpxor   %ymm2, %ymm2, %ymm2      /* accumulators for sum_j A[i][j]*x[j] */
    vpxor   %ymm3, %ymm3, %ymm3
    vpxor   %ymm4, %ymm4, %ymm4      /* accumulators for sum_j B[i][j]*x[j] */
    vpxor   %ymm5, %ymm5, %ymm5
    vxorpd  %xmm6, %xmm6, %xmm6      /* scalar tail accumulator (A) */
    vxorpd  %xmm7, %xmm7, %xmm7      /* scalar tail accumulator (B) */

    mov     %r8, %r11                /* x pointer */
    mov     %r10, %rax
    shr     $6, %rax                 /* number of 8-element groups = n/8 */
    test    %rax, %rax
    je      .Ltail

    /* ---------------- inner vector loop: 8 doubles per iteration -------- */
    .p2align 4
.Lvec:
    vmovupd (%rsi), %ymm12           /* A[i][j .. j+3] */
    vmovupd 32(%rsi), %ymm13         /* A[i][j+4 .. j+7] */
    vmovupd (%rdx), %ymm14           /* B[i][j .. j+3] */
    vmovupd 32(%rdx), %ymm15         /* B[i][j+4 .. j+7] */
    vmovupd (%r11), %ymm10           /* x[j .. j+3] */
    vmovupd 32(%r11), %ymm11         /* x[j+4 .. j+7] */

    vmulpd  %ymm12, %ymm10, %ymm12
    vaddpd  %ymm12, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm11, %ymm13
    vaddpd  %ymm13, %ymm3, %ymm3

    vmulpd  %ymm14, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm11, %ymm15
    vaddpd  %ymm15, %ymm5, %ymm5

    add     $64, %rsi
    add     $64, %rdx
    add     $64, %r11
    dec     %rax
    jne     .Lvec

    /* ---------------- scalar epilogue: n % 8 elements ------------------ */
.Ltail:
    mov     %r10, %rax
    shr     $3, %rax
    and     $7, %rax                 /* remaining elements */
    je      .Lreduce

.Lscalar:
    vmovsd  (%rsi), %xmm12
    vmovsd  (%rdx), %xmm14
    vmovsd  (%r11), %xmm10
    vmulsd  %xmm10, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm6, %xmm6
    vmulsd  %xmm10, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm7, %xmm7

    add     $8, %rsi
    add     $8, %rdx
    add     $8, %r11
    dec     %rax
    jne     .Lscalar

    /* ---------------- horizontal reduction and store ------------------- */
.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4

    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4

    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vaddsd  %xmm6, %xmm2, %xmm2      /* tmp[i] = sum_j A[i][j]*x[j] */
    vaddsd  %xmm7, %xmm4, %xmm4      /* sum_j  B[i][j]*x[j]         */

    vmovsd  %xmm2, (%rcx)            /* tmp[i] */
    vmulsd  %xmm0, %xmm2, %xmm8      /* alpha * tmp[i] */
    vmulsd  %xmm1, %xmm4, %xmm9      /* beta  * y_sum  */
    vaddsd  %xmm8, %xmm9, %xmm9
    vmovsd  %xmm9, (%r9)             /* y[i] = alpha*tmp[i] + beta*y[i] */

    /* ---------------- advance to the next row -------------------------- */
    add     %r10, %rsi
    add     %r10, %rdx
    add     $8, %rcx
    add     $8, %r9
    dec     %rdi
    jne     .Lrow

    vzeroupper
.Lret:
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
