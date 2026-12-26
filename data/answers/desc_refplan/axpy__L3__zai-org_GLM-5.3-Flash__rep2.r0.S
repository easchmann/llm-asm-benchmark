/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * y[i] += a * x[i] for i in [0, n).
 *
 * AVX (256-bit) for the body, scalar AVX for the tail.
 */

    .text
    .globl axpy
axpy:
    /* rdi = n, xmm0 = a, rsi = x, rdx = y */

    /* rax = n & ~3 : end index of the vectorized part */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* ymm0 = {a, a, a, a}; low 128-bit lane still broadcasts a,
       so xmm0 can be reused for the scalar tail */
    vpermilpd   $0, %xmm0, %xmm0        /* xmm0 = {a, a}      */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  /* ymm0 = {a, a, a, a} */

    xorl    %ecx, %ecx                  /* i = 0 */

    /* ---- vector loop: 4 doubles per iteration ------------------ */
.Lvec_loop:
    cmpq    %rax, %rcx                  /* i < n&~3 ? */
    jae     .Lscalar_loop
    vmovupd (%rsi,%rcx,8), %ymm1        /* x[i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1         /* a * x[i..i+3] */
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1 /* + y[i..i+3] */
    vmovupd %ymm1, (%rdx,%rcx,8)        /* y[i..i+3] = result */
    addq    $4, %rcx
    jmp     .Lvec_loop

    /* ---- scalar loop: remaining n mod 4 elements ---------------- */
.Lscalar_loop:
    cmpq    %rdi, %rcx                  /* i < n ? */
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1        /* x[i] */
    vmulsd  %xmm0, %xmm1, %xmm1         /* a * x[i] */
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1 /* + y[i] */
    vmovsd  %xmm1, (%rdx,%rcx,8)        /* y[i] = result */
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
