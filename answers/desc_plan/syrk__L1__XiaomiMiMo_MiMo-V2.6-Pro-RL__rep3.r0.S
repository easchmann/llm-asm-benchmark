/* --------------------------------------------------------------------
 * syrk(n, m, alpha, beta, C, A)
 *
 *   for i = 0..n-1:
 *       for j = 0..i:
 *           C[i][j] <- beta * C[i][j] + alpha * sum_k A[i][k]*A[j][k]
 *
 * C is n x n, A is n x m, both row-major.  Only the lower triangle of C
 * (j <= i, including the diagonal) is written; everything above the
 * diagonal is left untouched.  C and A do not overlap.  n, m >= 1.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI, no calls.
 * Uses SSE2 / AVX / AVX2 only (vmulpd + vaddpd, no FMA, no AVX-512).
 * --------------------------------------------------------------------
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .align  16
syrk:
        /* --------------------------------------------------------------
         * SysV AMD64 argument passing: INTEGER and SSE arguments are
         * numbered independently, each class in declaration order.
         *
         *   INTEGER class :  rdi = n,  rsi = m,  rdx = C,  rcx = A
         *   SSE     class :  xmm0 = alpha,  xmm1 = beta
         *
         * Callee-saved registers used (pushed here, popped at the end):
         *   rbx  = arow = 8*m     (row stride of A, in bytes)
         *   r12  = n
         *   r13  = Ai  = &A[i][0] (walking pointer, outer loop)
         *   r14  = Aj  = &A[j][0] (walking pointer, inner loop)
         *   r15  = Ci  = &C[i][0] (walking pointer, outer loop)
         * Caller-saved but never clobbered by anything (this is a leaf
         * function, so nothing may call): rsi = m, rcx = A base,
         * r11  = crow = 8*n      (row stride of C, in bytes)
         *   r8   = i,  r9 = j
         * Scratch only inside the dot product: rax = pA, rdx = pB,
         * r10 = chunk counter.  (rdx is free: the old C base is kept in r15.)
         * SIMD (all caller-saved): xmm14 = alpha, xmm15 = beta,
         *   ymm0..ymm3 = vector accumulators acc0..acc3,
         *   ymm4/ymm5 = vector loads, ymm6/ymm7 = reduction scratch,
         *   xmm8 = scalar tail accumulator, xmm9 = dot, xmm2 = reduction.
         * Stack usage: only the pushes above (rsp is not otherwise used,
         * no frame pointer, no red zone needed in a leaf function).
         * -------------------------------------------------------------- */

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15            /* 5 pushes: rsp is 16-byte aligned again */

        movq    %rdi, %r12              /* r12 = n                        */
        leaq    (,%rsi,8), %rbx         /* rbx = arow = 8*m               */
        leaq    (,%r12,8), %r11         /* r11 = crow = 8*n               */
        movq    %rdx, %r15              /* r15 = Ci  = C + i*8*n          */
        movq    %rcx, %r13              /* r13 = Ai  = A + i*8*m          */
        xorl    %r8d, %r8d              /* i = 0                          */
        vmovapd %xmm0, %xmm14           /* xmm14 = alpha                  */
        vmovapd %xmm1, %xmm15           /* xmm15 = beta                   */

        testq   %r12, %r12              /* n == 0 -> nothing to do        */
        jle     .Lend

        .align  16
/* ==================================================================
 * Outer loop: i = 0 .. n-1  (exactly n iterations)
 *   Aj restarts at A for every i, so Aj walks rows 0..i of A
 *   while the inner loop walks j = 0..i inclusive.
 * ================================================================== */
.Louter:
        movq    %rcx, %r14              /* r14 = Aj = A + j*8*m           */
        xorl    %r9d, %r9d              /* j = 0                          */

        .align  16
/* ==================================================================
 * Inner loop: j = 0 .. i inclusive (exactly i+1 iterations).
 * Because j never exceeds i, indices above the diagonal of C are
 * never addressed at all; C is written strictly inside row i, at
 * address r15 + 8*j.
 * ================================================================== */
.Linner:
        /* ---- dot = sum_k A[i][k] * A[j][k] ------------------------- */
        movq    %r13, %rax              /* pA = &A[i][0]                  */
        movq    %r14, %rdx              /* pB = &A[j][0]                  */
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 = 0                       */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 = 0                       */
        vxorpd  %ymm2, %ymm2, %ymm2     /* acc2 = 0                       */
        vxorpd  %ymm3, %ymm3, %ymm3     /* acc3 = 0                       */

        /* Phase 1: n16 = floor(m/16) blocks of 16 doubles (128 bytes).
         * The three phases cover the row exactly:
         *   16*floor(m/16) + 4*(floor(m/4) mod 4) + (m mod 4) = m,
         * so no read ever crosses the end of an A row.                  */
        movq    %rsi, %r10
        shrq    $4, %r10                /* n16 = m >> 4                   */
        testq   %r10, %r10
        jz      .Lp2

        .align  16
.Lp1:
        vmovupd   (%rax), %ymm4         /* A[i][k..k+3]                   */
        vmovupd   (%rdx), %ymm5         /* A[j][k..k+3]                   */
        vmulpd    %ymm5, %ymm4, %ymm4   /* products (mul+add, no FMA)     */
        vaddpd    %ymm4, %ymm0, %ymm0
        vmovupd 32(%rax), %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm1, %ymm1
        vmovupd 64(%rax), %ymm4
        vmovupd 64(%rdx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm2, %ymm2
        vmovupd 96(%rax), %ymm4
        vmovupd 96(%rdx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm3, %ymm3   /* 4 accs break the add latency  */
        addq    $128, %rax
        addq    $128, %rdx
        decq    %r10
        jnz     .Lp1

.Lp2:
        /* Phase 2: n4 = floor(m/4) mod 4 leftover blocks of 4 doubles.
         * xmm8 (scalar tail accumulator) is cleared here, before it can
         * possibly be skipped past.                                     */
        movq    %rsi, %r10
        shrq    $2, %r10
        andq    $3, %r10                /* n4 = (m >> 2) & 3 (0..3)       */
        vxorpd  %ymm8, %ymm8, %ymm8     /* scalar accumulator = 0         */
        testq   %r10, %r10
        jz      .Lp3

.Lp2l:
        vmovupd  (%rax), %ymm4
        vmovupd  (%rdx), %ymm5
        vmulpd   %ymm5, %ymm4, %ymm4
        vaddpd   %ymm4, %ymm0, %ymm0
        addq     $32, %rax
        addq     $32, %rdx
        decq     %r10
        jnz      .Lp2l

.Lp3:
        /* Phase 3: nS = m mod 4 scalar leftovers (< 4 doubles).
         * AVX2 has no masked double loads, and the tail is at most 3
         * elements, so a scalar loop is the simplest exact answer.      */
        movq    %rsi, %r10
        andq    $3, %r10                /* nS = m & 3 (0..3)              */
        testq   %r10, %r10
        jz      .Lreduce

.Lp3l:
        vmovsd  (%rax), %xmm4
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %rax
        addq    $8, %rdx
        decq    %r10
        jnz     .Lp3l

        /* ---- horizontal reduction of acc0..acc3 + scalar tail ------- */
.Lreduce:
        vaddpd        %ymm1, %ymm0, %ymm0
        vaddpd        %ymm3, %ymm2, %ymm2
        vaddpd        %ymm2, %ymm0, %ymm0   /* 4 doubles left           */
        vextractf128  $1, %ymm0, %xmm2
        vaddpd        %xmm2, %xmm0, %xmm0   /* 2 doubles left           */
        vunpckhpd     %xmm0, %xmm0, %xmm2
        vaddsd        %xmm2, %xmm0, %xmm9   /* vector part of dot       */
        vaddsd        %xmm8, %xmm9, %xmm9   /* plus scalar tail = dot   */

        /* ---- C[i][j] = beta * C[i][j] + alpha * dot ----------------- */
        vmulsd        %xmm14, %xmm9, %xmm9  /* alpha * dot              */
        vmovsd        (%r15,%r9,8), %xmm8   /* old C[i][j]              */
        vmulsd        %xmm15, %xmm8, %xmm8  /* beta * C[i][j]           */
        vaddsd        %xmm9, %xmm8, %xmm8
        vmovsd        %xmm8, (%r15,%r9,8)   /* write C[i][j] in place   */

        addq    %rbx, %r14                  /* Aj += arow               */
        incq    %r9                         /* j++                      */
        cmpq    %r8, %r9                    /* j <= i ?                 */
        jle     .Linner

        /* ---- end of inner loop: next row of C and of A -------------- */
        addq    %r11, %r15                  /* Ci += crow               */
        addq    %rbx, %r13                  /* Ai += arow               */
        incq    %r8                         /* i++                      */
        cmpq    %r12, %r8                   /* i < n ?                  */
        jl      .Louter

.Lend:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
