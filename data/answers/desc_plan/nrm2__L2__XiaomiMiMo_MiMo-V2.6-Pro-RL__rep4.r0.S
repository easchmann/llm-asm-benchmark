/*
 * double nrm2(long n, const double *x);
 *
 * Euclidean norm  ||x||_2 = sqrt( sum_{i=0}^{n-1} x[i]^2 ).
 *
 * System V AMD64 ABI (Linux):
 *   rdi = n  (long, n >= 1)
 *   rsi = x  (const double *)
 *   result in xmm0 (lane 0)
 *
 * Pure leaf function: no calls, no stack frame, no callee-saved registers
 * touched.  Only SSE2 / AVX / AVX2 instructions are used (no AVX-512, no FMA).
 *
 * Algorithm
 * ---------
 * One pass over the array, squaring each element and accumulating the squares
 * in several independent lanes, one final square root.
 *
 *   n = 16*c1 + 4*c2 + 2*c3 + c4        with
 *   c1 = n >> 4        full 16-double (128 byte) macro blocks
 *   c2 = (n >> 2) & 3  remaining 4-double (32 byte) blocks
 *   c3 = (n >> 1) & 1  2-double (16 byte) tail present?
 *   c4 = n & 1         1-double (8 byte) tail present?
 *
 * The four stages run in that order over a single advancing pointer rsi, so
 * 128*c1 + 32*c2 + 16*c3 + 8*c4 == 8*n bytes are consumed exactly once and no
 * load ever reads outside x[0 .. n-1] (tails use 128-bit/scalar loads only).
 *
 * Accumulators (all zeroed first, so skipped stages contribute nothing):
 *   ymm0..ymm3   four independent 4-lane sums of the macro loop
 *   ymm8         4-lane sum of the leftover 4-double blocks
 *   xmm10        2-lane sum of the 2-double tail  (upper ymm10 lanes stay 0)
 *   xmm12        scalar sum of the 1-double tail (and final scalar merge)
 *
 * Numerical notes: the literal sum of squares is formed; no scaling is applied,
 * so |x[i]| >= ~1.34e154 overflows the square to +inf (result +inf) and tiny
 * squares may underflow to 0.  NaN/Inf in x propagate.  The sum is spread over
 * 16 lanes, which halves the usual catastrophic-cancellation exposure compared
 * with a purely scalar accumulation.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        /* ---------- stage 0: setup ---------- */

        /* zero all accumulators */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm8, %ymm8, %ymm8
        vpxor   %xmm10, %xmm10, %xmm10
        vpxor   %xmm12, %xmm12, %xmm12

        /* n <= 0 is not expected by the spec; in that case return 0.0 */
        testq   %rdi, %rdi
        jle     .Lreduce

        /* split n:  rax = c1, rcx = c2, rdx = c3, r8 = c4 */
        movq    %rdi, %rax
        shrq    $4, %rax                 /* c1 = floor(n/16) */

        movq    %rdi, %rcx
        shrq    $2, %rcx
        andq    $3, %rcx                 /* c2 = (n >> 2) & 3   */

        movq    %rdi, %rdx
        shrq    $1, %rdx
        andq    $1, %rdx                 /* c3 = (n >> 1) & 1   */

        movq    %rdi, %r8
        andq    $1, %r8                  /* c4 = n & 1          */

        /* rsi already holds the base address x (running pointer) */

        /* ---------- stage 1: macro blocks of 16 doubles (128 bytes) ---------- */
        testq   %rax, %rax
        je      .Lblock4_stage
        .p2align 4
.Lmacro:
        vmovupd (%rsi),      %ymm4
        vmovupd 32(%rsi),    %ymm5
        vmovupd 64(%rsi),    %ymm6
        vmovupd 96(%rsi),    %ymm7

        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0      /* four independent add chains */
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $128, %rsi
        decq    %rax
        jne     .Lmacro

        /* ---------- stage 2: leftover 4-double blocks (32 bytes) ---------- */
.Lblock4_stage:
        testq   %rcx, %rcx
        je      .Lpair_stage
        .p2align 4
.Lblock4:
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm8, %ymm8
        addq    $32, %rsi
        decq    %rcx
        jne     .Lblock4

        /* ---------- stage 3: 2-double tail (16 bytes, no over-read) ---------- */
.Lpair_stage:
        testq   %rdx, %rdx
        je      .Lsingle_stage
        vmovupd (%rsi), %xmm11
        vmulpd  %xmm11, %xmm11, %xmm11
        vaddpd  %xmm11, %xmm10, %xmm10    /* VEX.128: ymm10 hi lanes stay 0 */
        addq    $16, %rsi

        /* ---------- stage 4: 1-double tail (8 bytes) ---------- */
.Lsingle_stage:
        testq   %r8, %r8
        je      .Lreduce
        vmovsd  (%rsi), %xmm13
        vmulsd  %xmm13, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12

        /* ---------- stage 5: reduction + sqrt ---------- */
.Lreduce:
        vaddpd  %ymm1,  %ymm0, %ymm0
        vaddpd  %ymm3,  %ymm2, %ymm2
        vaddpd  %ymm2,  %ymm0, %ymm0
        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm10, %ymm0, %ymm0      /* zero contribution in lanes 2,3 */

        vextractf128 $1, %ymm0, %xmm1     /* high 128 bits -> xmm1 */
        vaddpd  %xmm1, %xmm0, %xmm0       /* 2 lanes left         */
        vunpckhpd %xmm0, %xmm0, %xmm1     /* lane1 -> lane0 of xd1 */
        vaddsd  %xmm1, %xmm0, %xmm0       /* one scalar sum        */
        vaddsd  %xmm12, %xmm0, %xmm0      /* + 1-double tail       */
        vsqrtsd %xmm0, %xmm0, %xmm0

        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
