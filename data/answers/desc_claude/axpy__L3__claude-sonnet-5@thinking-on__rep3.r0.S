/* void axpy(long n, double a, const double *x, double *y)
 *
 * SysV AMD64 calling convention:
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *   rdx = y
 *
 * Computes y[i] = a * x[i] + y[i] for i in [0, n).
 * Uses AVX (256-bit) for groups of 4 doubles, with a scalar
 * remainder loop for the tail. No FMA instructions are used
 * (only SSE2/AVX/AVX2), per the requirements.
 */

    .globl axpy
    .text
    .p2align 4
axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      /* ymm0 = { a, a, a, a } */

    xorq    %rcx, %rcx             /* rcx = current index */
    movq    %rdi, %rax
    andq    $-4, %rax              /* rax = n rounded down to multiple of 4 */

    cmpq    %rax, %rcx
    jge     .Lrem

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   /* ymm1 = x[i..i+3] */
    vmovupd (%rdx,%rcx,8), %ymm2   /* ymm2 = y[i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1    /* ymm1 = a * x[i..i+3] */
    vaddpd  %ymm1, %ymm2, %ymm2    /* ymm2 = y[i..i+3] + a*x[i..i+3] */
    vmovupd %ymm2, (%rdx,%rcx,8)   /* store result */

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvec_loop

.Lrem:
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lrem_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmovsd  (%rdx,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lrem_loop

.Ldone:
    vzeroupper
    ret
