/*  double dot(long n, const double *x, const double *y);
 *
 *  System V AMD64 ABI:  n -> %rdi,  x -> %rsi,  y -> %rdx,  result -> %xmm0
 *
 *  Decomposition:  n = 8*a + 4*b + c
 *      a = n >> 3        number of 8-element AVX blocks (2 ymm blocks of 4)
 *      b = (n >> 2) & 1  one optional block of 4 elements
 *      c = n & 3         leftover scalar elements (0..3)
 *    -> 8*a + 4*b + c == n, phases cover [0,8a), [8a,8a+4), [8a+4b, n)
 *
 *  Only caller-saved registers are used; nothing is saved/restored.
 *  No calls, no stack access, no x87, no AVX-512.
 */

        .file   "dot.s"
        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* ---- Phase 0: accumulators ---------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* A : 4 lane partial sums       */
        vxorpd  %ymm1, %ymm1, %ymm1     /* B : 4 lane partial sums       */
        xorpd   %xmm3, %xmm3, %xmm3     /* scalar tail accumulator (0.0) */
        vzeroall? /* placeholder removed */

        /* n <= 0: return +0.0 (defensive; n >= 1 is guaranteed) */
        testq   %rdi, %rdi
        jle     .Lret_zero

        movq    %rdi, %rax
        shrq    $3, %rax                /* a = n >> 3  (8-element blocks)*/
        movq    %rdi, %rcx
        andq    $3, %rcx                /* c = n & 3   (scalar tail)     */

        /* ---- Phase 1: main loop, 8 doubles per iteration ------------- */
        testq   %rax, %rax
        je      .Lno_vec

        .p2align 4
.Lvec_loop:
        vmovupd (%rsi), %ymm2           /* x[8k   .. 8k+3]               */
        vmovupd 32(%rsi), %ymm3         /* x[8k+4 .. 8k+7]               */
        vmovupd (%rdx), %ymm4           /* y[8k   .. 8k+3]               */
        vmovupd 32(%rdx), %ymm5         /* y[8k+4 .. 8k+7]               */
        vmulpd  %ymm4, %ymm2, %ymm6
        vmulpd  %ymm5, %ymm3, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rax
        jne     .Lvec_loop

.Lno_vec:
        /* ---- Phase 2: one optional 4-element block ------------------- */
        testb   $4, %dil                /* bit 2 of n == b               */
        je      .Lno_block4

        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx

.Lno_block4:
        /* ---- Phase 3: scalar tail, c elements ------------------------ */
        testq   %rcx, %rcx
        je      .Lno_tail

        .p2align 4
.Ltail_loop:
        vmovsd  (%rsi), %xmm5
        vmovsd  (%rdx), %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Ltail_loop

.Lno_tail:
        /* ---- Phase 4: horizontal reduction and return ---------------- */
        vaddpd  %ymm1, %ymm0, %ymm0            /* A+B, 4 lanes          */
        vextractf128 $1, %ymm0, %xmm4          /* upper 2 lanes         */
        vaddpd  %xmm4, %xmm0, %xmm5            /* 2 lanes               */
        vhaddpd %xmm5, %xmm5, %xmm0            /* 1 lane = vector sum   */
        vaddsd  %xmm3, %xmm0, %xmm0            /* plus scalar tail      */
        vzeroupper
        ret

.Lret_zero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
