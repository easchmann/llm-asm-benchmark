/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1 += A   * y_1
 *   x2 += A^T * y_2
 *
 * A is n x n, row-major.  AVX (256-bit) with plain mul/add, no AVX-512,
 * no calls, no stack usage (caller-saved registers only).
 *
 * SysV: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 */

    .text
    .p2align 4
    .globl  mvt
    .type   mvt, @function
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax              /* rax = n & ~3 : vectorised columns */
    xorl    %r10d, %r10d           /* i = 0 */

    .p2align 4
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2    /* 4-lane dot product accumulator     */
    vxorpd  %xmm6, %xmm6, %xmm6    /* scalar accumulator                 */
    vbroadcastsd (%r8,%r10,8), %ymm3   /* y_2[i] broadcast over 4 lanes   */
    vmovsd  (%r8,%r10,8), %xmm7        /* y_2[i] as a scalar              */
    xorl    %r11d, %r11d           /* j = 0 */

    /* guard: the vector loop must not run when n & ~3 == 0 */
    cmpq    %rax, %r11
    jge     .Lvdone

    .p2align 4
.Lvloop:                           /* columns j .. j+3 of row i */
    vmovupd (%r9,%r11,8), %ymm0        /* A[i][j..j+3]            */
    vmovupd (%rcx,%r11,8), %ymm1       /* y_1[j..j+3]             */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm2        /* sum += A[i][j]*y_1[j]   */
    vmulpd  %ymm0, %ymm3, %ymm5        /* A[i][j..]*y_2[i]        */
    vmovupd (%rdx,%r11,8), %ymm4       /* x2[j..j+3]              */
    vaddpd  %ymm4, %ymm5, %ymm4        /* x2 += A[i][j]*y_2[i]    */
    vmovupd %ymm4, (%rdx,%r11,8)
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvloop

.Lvdone:
    /* horizontal reduction of ymm2 -> xmm6 */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm6

    .p2align 4
.Lsloop:                           /* tail columns j .. n-1 of row i */
    cmpq    %rdi, %r11
    jge     .Lrowend
    vmovsd  (%r9,%r11,8), %xmm0        /* A[i][j]                 */
    vmulsd  (%rcx,%r11,8), %xmm0, %xmm1
    vaddsd  %xmm6, %xmm1, %xmm6        /* sum += A[i][j]*y_1[j]   */
    vmulsd  %xmm7, %xmm0, %xmm1        /* A[i][j]*y_2[i]          */
    vmovsd  (%rdx,%r11,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm2
    vmovsd  %xmm2, (%rdx,%r11,8)       /* x2[j] += A[i][j]*y_2[i] */
    incq    %r11
    jmp     .Lsloop

.Lrowend:
    vmovsd  (%rsi,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm6, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)       /* x1[i] += sum            */
    leaq    (%r9,%rdi,8), %r9          /* next row of A (8*n)     */
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
    ret
    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
