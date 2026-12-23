/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n  = %rdi    alpha = %xmm0   beta = %xmm1
 *   A  = %rsi    B     = %rdx    tmp  = %rcx
 *   x  = %r8     y     = %r9
 *
 * A and B are n x n matrices in row-major order; each row is streamed
 * through the inner loop in 8-element blocks (2 x ymm) followed by a
 * scalar epilogue of n % 8 elements.
 *
 * The inner loop advances the A and B row pointers by exactly 8*n bytes,
 * so after finishing a row the pointers already point at the next row and
 * must NOT be advanced again.  Only the x pointer has to be restarted for
 * every row.
 *
 * Register use in the row loop:
 *   %rdi  = rows left           %r10 = 8*n (row byte stride)
 *   %rsi  = running ptr into row i of A
 *   %rdx  = running ptr into row i of B
 *   %r11  = running ptr into x
 *   %rcx  = running ptr into tmp (= &tmp[i])
 *   %r9   = running ptr into y  (= &y[i])
 *   %rax  = inner loop counters (n/8 blocks, then n%8 tail)
 *   %xmm0/%xmm1 = alpha/beta (never clobbered)
 *   ymm2,ymm3 -> sum_j A[i][j]*x[j]   ymm4,ymm5 -> sum_j B[i][j]*x[j]
 *   xmm6,xmm7 -> scalar tail accumulators
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    test    %rdi, %rdi
    jle     .Lret

    lea     (,%rdi,8), %r10              /* r10 = 8*n : byte stride of a row */

    /* ------------------------- row loop ------------------------------- */
    .p2align 4
.Lrow:
    vpxor   %ymm2, %ymm2, %ymm2          /* A accumulators */
    vpxor   %ymm3, %ymm3, %ymm3
    vpxor   %ymm4, %ymm4, %ymm4          /* B accumulators */
    vpxor   %ymm5, %ymm5, %ymm5
    vxorpd  %xmm6, %xmm6, %xmm6          /* scalar tail accumulators */
    vxorpd  %xmm7, %xmm7, %xmm7

    mov     %r8, %r11                    /* r11 = x (restart every row) */

    mov     %r10, %rax
    shr     $6, %rax                     /* rax = n/8 full 8-element blocks */
    test    %rax, %rax
    je      .Ltail

    /* ---------------- inner vector loop: 8 doubles per iteration ------- */
    .p2align 4
.Lvec:
    vmovupd (%rsi), %ymm10               /* A[i][j..j+3]   */
    vmovupd 32(%rsi), %ymm11             /* A[i][j+4..j+7] */
    vmovupd (%rdx), %ymm12               /* B[i][j..j+3]   */
    vmovupd 32(%rdx), %ymm13             /* B[i][j+4..j+7] */
    vmovupd (%r11), %ymm14               /* x[j..j+3]      */
    vmovupd 32(%r11), %ymm15             /* x[j+4..j+7]    */

    vmulpd  %ymm10, %ymm14, %ymm10
    vaddpd  %ymm10, %ymm2, %ymm2
    vmulpd  %ymm11, %ymm15, %ymm11
    vaddpd  %ymm11, %ymm3, %ymm3

    vmulpd  %ymm12, %ymm14, %ymm12
    vaddpd  %ymm12, %ymm4, %ymm4
    vmulpd  %ymm13, %ymm15, %ymm13
    vaddpd  %ymm13, %ymm5, %ymm5

    add     $64, %rsi
    add     $64, %rdx
    add     $64, %r11
    dec     %rax
    jne     .Lvec

    /* ---------------- scalar epilogue: n % 8 elements ------------------ */
.Ltail:
    mov     %r10, %rax
    shr     $3, %rax
    and     $7, %rax                     /* rax = n % 8 */
    je      .Lreduce

    .p2align 4
.Lscalar:
    vmovsd  (%rsi), %xmm10
    vmovsd  (%rdx), %xmm11
    vmovsd  (%r11), %xmm12

    vmulsd  %xmm10, %xmm12, %xmm10
    vaddsd  %xmm10, %xmm6, %xmm6
    vmulsd  %xmm11, %xmm12, %xmm11
    vaddsd  %xmm11, %xmm7, %xmm7

    add     $8, %rsi
    add     $8, %rdx
    add     $8, %r11
    dec     %rax
    jne     .Lscalar

    /* ---------------- horizontal reduction and stores ------------------ */
.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4

    vextractf128 $1, %ymm2, %xmm10
    vaddpd  %xmm10, %xmm2, %xmm2
    vextractf128 $1, %ymm4, %xmm11
    vaddpd  %xmm11, %xmm4, %xmm4

    vunpckhpd %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm2, %xmm2
    vunpckhpd %xmm4, %xmm4, %xmm11
    vaddsd  %xmm11, %xmm4, %xmm4

    vaddsd  %xmm6, %xmm2, %xmm2          /* tmp[i] = sum_j A[i][j]*x[j] */
    vaddsd  %xmm7, %xmm4, %xmm4          /* sum_j  B[i][j]*x[j]        */

    vmovsd  %xmm2, (%rcx)                /* tmp[i] */

    vmulsd  %xmm0, %xmm2, %xmm10         /* alpha * tmp[i] */
    vmulsd  %xmm1, %xmm4, %xmm11         /* beta  * y[i]   */
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r9)                /* y[i] */

    /* ---------- advance to next row: only tmp/y (rows already there) --- */
    add     $8, %rcx
    add     $8, %r9
    dec     %rdi
    jne     .Lrow

    vzeroupper
.Lret:
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
