    .text
    .globl  dot
    .type   dot, @function
dot:
    /*
     * double dot(long n, const double *x, const double *y)
     *   %rdi = n, %rsi = x, %rdx = y, result in %xmm0 (low 64 bits).
     *
     * Register plan:
     *   %rdi   n (unchanged)
     *   %rsi   x base (unchanged)
     *   %rdx   y base (unchanged)
     *   %rax   scratch / loop bound: vec_end = n & ~3
     *   %rcx   element index i
     *   %ymm0  4-lane accumulator (AVX2 phase)
     *   %xmm1  2-lane accumulator (SSE2 phase)
     *   %xmm2  scalar  accumulator (tail phase)
     *   ymm3/xmm3, ymm4/xmm4  load temporaries
     *
     * All loads are unaligned; exactly 8*n bytes are read from each array.
     * No callee-saved registers and no stack are used.
     */

    xorq    %rcx, %rcx              /* i = 0                          */
    movq    %rdi, %rax
    andq    $-4, %rax               /* vec_end = n & ~3               */
    vxorpd  %ymm0, %ymm0, %ymm0     /* 4-lane accumulator = 0         */
    vxorpd  %xmm1, %xmm1, %xmm1     /* 2-lane accumulator = 0         */
    vxorpd  %xmm2, %xmm2, %xmm2     /* scalar accumulator = 0         */

    testq   %rax, %rax
    jz      .Lpair                  /* n < 4: nothing to vectorize    */

    /* ---------------- Phase A: AVX2, 4 doubles per iteration ------- */
.Lloop4:
    cmpq    %rax, %rcx
    jge     .Lpair
    vmovupd (%rsi,%rcx,8), %ymm3
    vmovupd (%rdx,%rcx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lloop4

    /* ---------------- Phase B: SSE2, 2 doubles (at most once) ------ */
.Lpair:
    movq    %rdi, %rax
    subq    %rcx, %rax              /* remaining = n - i              */
    cmpq    $2, %rax
    jl      .Lscalar
    vmovupd (%rsi,%rcx,8), %xmm3
    vmovupd (%rdx,%rcx,8), %xmm4
    vmulpd  %xmm4, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    addq    $2, %rcx

    /* ---------------- Phase C: scalar tail (at most one) ----------- */
.Lscalar:
    cmpq    %rdi, %rcx
    jge     .Lreduce
    vmovsd  (%rsi,%rcx,8), %xmm3
    vmovsd  (%rdx,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    /* ---------------- Horizontal reduction ------------------------ */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm3   /* upper 2 lanes                  */
    vaddpd  %xmm3, %xmm0, %xmm0     /* fold to 2 lanes                */
    vaddpd  %xmm1, %xmm0, %xmm0     /* add pair accumulator           */
    vunpckhpd %xmm0, %xmm0, %xmm3   /* xmm3[0] = xmm0[1]              */
    vaddsd  %xmm3, %xmm0, %xmm0     /* fold to 1 lane                 */
    vaddsd  %xmm2, %xmm0, %xmm0     /* add scalar accumulator         */

    vzeroupper
    ret

    .size   dot, .-dot

    .section        .note.GNU-stack,"",@progbits
