.section .rodata
.align 32
.LC_one_third:
    .double 0.33333333333333331, 0.33333333333333331
    .double 0.33333333333333331, 0.33333333333333331

.section .text
.align 16
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Arguments:
     *   rdi = tsteps (long)
     *   rsi = n (long)
     *   rdx = A (double*)
     *   rcx = B (double*)
     *
     * Volatile registers used: r8, r9, r10, r11, ymm0-ymm3, xmm0, xmm3
     */

    testq   %rdi, %rdi          /* if tsteps == 0 return */
    jz      .Lreturn

    /* Load constant 1/3 into ymm3 (4 lanes) and xmm3 (low lane) */
    vmovapd .LC_one_third(%rip), %ymm3
    vmovq   %xmm3, %xmm3        /* ensure upper bits of xmm3 are zeroed? vmovapd loads 256 bits, xmm3 is lower 128. */

.Louter_loop:
    /* ---------- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i=1..n-2 ---------- */
    /* r8 = pointer to A[i] (starts at A+8) */
    /* r9 = pointer to B[i] (starts at B+8) */
    /* r10 = vector loop limit address (A + 8*(n-4)) */
    leaq    8(%rdx), %r8        /* pA = A + 8 (index 1) */
    leaq    8(%rcx), %r9        /* pB = B + 8 (index 1) */
    leaq    -32(%rdx,%rsi,8), %r10  /* limit_vec = A + 8*n - 32 = A + 8*(n-4) */

.Lvec_loop_b:
    cmpq    %r8, %r10
    jbe     .Lscalar_loop_b     /* if pA >= limit_vec, go to scalar */

    /* Vectorized stencil for 4 doubles */
    vmovupd -8(%r8), %ymm0      /* A[i-1], A[i], A[i+1], A[i+2] */
    vmovupd (%r8), %ymm1        /* A[i], A[i+1], A[i+2], A[i+3] */
    vmovupd 8(%r8), %ymm2       /* A[i+1], A[i+2], A[i+3], A[i+4] */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0 /* multiply by 1/3 */

    vmovupd %ymm0, (%r9)        /* store to B[i]..B[i+3] */

    addq    $32, %r8            /* advance by 4 doubles (32 bytes) */
    addq    $32, %r9
    jmp     .Lvec_loop_b

.Lscalar_loop_b:
    /* Scalar cleanup for remaining 0..3 elements */
    /* r10 = scalar limit address (A + 8*(n-1)) */
    leaq    -8(%rdx,%rsi,8), %r10  /* A + 8*n - 8 = A + 8*(n-1) */

.Lscalar_body_b:
    cmpq    %r8, %r10
    jbe     .Lphase1_done       /* if pA >= limit_scalar, done */

    vmovsd  -8(%r8), %xmm0      /* A[i-1] */
    vaddsd  (%r8), %xmm0, %xmm0 /* + A[i] */
    vaddsd  8(%r8), %xmm0, %xmm0 /* + A[i+1] */
    vmulsd  %xmm3, %xmm0, %xmm0 /* * 1/3 */
    vmovsd  %xmm0, (%r9)        /* B[i] */

    addq    $8, %r8
    addq    $8, %r9
    jmp     .Lscalar_body_b

.Lphase1_done:

    /* ---------- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i=1..n-2 ---------- */
    /* Swap roles: src=B, dst=A */
    leaq    8(%rcx), %r8        /* pB = B + 8 */
    leaq    8(%rdx), %r9        /* pA = A + 8 */
    leaq    -32(%rcx,%rsi,8), %r10  /* limit_vec = B + 8*(n-4) */

.Lvec_loop_a:
    cmpq    %r8, %r10
    jbe     .Lscalar_loop_a

    vmovupd -8(%r8), %ymm0
    vmovupd (%r8), %ymm1
    vmovupd 8(%r8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0

    vmovupd %ymm0, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    jmp     .Lvec_loop_a

.Lscalar_loop_a:
    leaq    -8(%rcx,%rsi,8), %r10  /* limit_scalar = B + 8*(n-1) */

.Lscalar_body_a:
    cmpq    %r8, %r10
    jbe     .Lphase2_done

    vmovsd  -8(%r8), %xmm0
    vaddsd  (%r8), %xmm0, %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    jmp     .Lscalar_body_a

.Lphase2_done:

    /* Decrement tsteps and loop */
    decq    %rdi
    jnz     .Louter_loop

.Lreturn:
    ret

.size jacobi1d, .-jacobi1d
