/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64, GNU assembler, AT&T syntax.
 * n        -> rdi (64-bit element count, n >= 1)
 * x        -> rsi
 * y        -> rdx
 * returns  -> xmm0 (double)
 *
 * Unrolled 4x-accumulator AVX2-style main loop over blocks of 16 doubles,
 * followed by a 4-wide vector tail loop and a scalar loop for the final
 * 0..3 elements.  Only volatile (caller-saved) registers are used, so no
 * callee-saved state is touched and no stack frame is needed.
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* ---- Phase 0: split n into q = n/16 and r = n mod 16 ---- */
    movq    %rdi, %rax              /* rax = q (loop counter for main loop)  */
    movq    %rdi, %r8               /* r8  = r (remainder counter)           */
    andq    $15,  %r8               /* r = n & 15  (n >= 1, so exact)        */
    shrq    $4,   %rax              /* q = n >> 4  (logical, n positive)     */

    /* ---- Zero all vector accumulators (also breaks dependency chains) ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4     /* tail vector accumulator */

    /* ---- Phase 1: main loop, 16 doubles per iteration ---- */
    testq   %rax, %rax
    jz      .Lmain_done

.Lmain_loop:
    vmovupd  0(%rsi),  %ymm6
    vmovupd 32(%rsi),  %ymm7
    vmovupd 64(%rsi),  %ymm8
    vmovupd 96(%rsi),  %ymm9

    vmulpd   0(%rdx),  %ymm6, %ymm6
    vmulpd  32(%rdx),  %ymm7, %ymm7
    vmulpd  64(%rdx),  %ymm8, %ymm8
    vmulpd  96(%rdx),  %ymm9, %ymm9

    vaddpd   %ymm6, %ymm0, %ymm0
    vaddpd   %ymm7, %ymm1, %ymm1
    vaddpd   %ymm8, %ymm2, %ymm2
    vaddpd   %ymm9, %ymm3, %ymm3

    addq    $128, %rsi              /* advance x by 16 doubles */
    addq    $128, %rdx              /* advance y by 16 doubles */
    decq    %rax
    jnz     .Lmain_loop

.Lmain_done:
    /* ---- Phase 2: combine and horizontally reduce main accumulators ---- */
    vaddpd  %ymm2, %ymm0, %ymm0     /* lanes: acc0+acc0', acc1+acc1', ...  */
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0     /* lane0 = (e1+e0), lane1 = (e3+e2)    */
    vhaddpd %ymm0, %ymm0, %ymm0     /* lane0 = full sum of main loop       */
    /* xmm0 lane 0 now holds the main-loop total */

    /* ---- Phase 3: 4-wide vector tail loop (while r8 >= 4) ---- */
    cmpq    $4, %r8
    jb      .Lscalar

.Ltail4_loop:
    vmovupd (%rsi), %ymm6
    vmulpd  (%rdx), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    addq    $32, %rsi               /* advance by 4 doubles */
    addq    $32, %rdx
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Ltail4_loop

    /* reduce ymm4 to a scalar and fold into the running total */
    vhaddpd %ymm4, %ymm4, %ymm4
    vhaddpd %ymm4, %ymm4, %ymm4     /* xmm4 lane 0 = tail-vector total */
    vaddsd  %xmm4, %xmm0, %xmm0

.Lscalar:
    /* ---- Phase 4: scalar loop for the last 0..3 elements ---- */
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm5
    mulsd   (%rdx), %xmm5
    addsd   %xmm5, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
