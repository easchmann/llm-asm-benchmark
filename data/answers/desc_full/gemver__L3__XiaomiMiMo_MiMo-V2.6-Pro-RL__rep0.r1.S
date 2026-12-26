/*
 * gemver -- x86-64 assembly, System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z);
 *
 * A is an n x n row-major matrix (element (i,j) at A[i*n + j]); u1, v1,
 * u2, v2, w, x, y, z are length-n vectors.  A, w and x are both input and
 * output.  No two arrays overlap.  n >= 1.
 *
 *   Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   Phase 2:  x[j]    += beta * A[i][j] * y[i]        (x += beta * A^T * y)
 *   Phase 3:  x[i]    += z[i]
 *   Phase 4:  w[i]    += alpha * sum_j A[i][j]*x[j]   (w += alpha * A * x)
 *
 * Only AVX / AVX2 (256-bit, 4 doubles per vector) is used; no FMA, no
 * AVX-512, no calls.  Vector loops process 8 doubles per iteration; the
 * leftover 0..7 doubles are handled in scalar code.  All loads/stores are
 * unaligned (vmovupd), so no particular alignment is required.
 */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        /* ---- prologue ------------------------------------------------ */
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        /* Argument registers on entry:
         *   rdi = n,  xmm0 = alpha,  xmm1 = beta,
         *   rsi = A,  rdx = u1,  rcx = v1,  r8 = u2,  r9 = v2,
         *   16(%rbp) = w,  24(%rbp) = x,  32(%rbp) = y,  40(%rbp) = z
         *
         * Stack map (rbp-relative):
         *    8(%rbp) = return address,  0(%rbp) = saved rbp
         *   -8(%rbp) = saved rbx, -16 = saved r12, -24 = saved r13,
         *  -32(%rbp) = saved r14, -40 = saved r15
         *  -48(%rbp) = s   = row stride in bytes = 8*n
         *  -56(%rbp) = bw  = bytes handled by vector loops = 8*(n & ~7)
         *  -64(%rbp) = alpha
         *  -72(%rbp) = beta
         *
         * Fixed state (callee-saved) for the whole function:
         *   r12 = n,  r13 = A,  r14 = u1,  r15 = v1,  rbx = u2
         */
        movq    %rdi, %r12              /* n  */
        movq    %rsi, %r13              /* A  */
        movq    %rdx, %r14              /* u1 */
        movq    %rcx, %r15              /* v1 */
        movq    %r8,  %rbx              /* u2 */
        vmovsd  %xmm0, -64(%rbp)        /* alpha */
        vmovsd  %xmm1, -72(%rbp)        /* beta  */

        leaq    (,%r12,8), %rax
        movq    %rax, -48(%rbp)         /* s  = 8*n        */
        andq    $-64, %rax
        movq    %rax, -56(%rbp)         /* bw = 8*(n & ~7) */

        /* ==================================================================
         * Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
         *   r8 = v2,  r9 = i,  rdi = row pointer,
         *   rsi = column byte offset,  rdx = byte limit
         * ================================================================== */
        movq    %r9, %r8                /* r8 = v2            */
        xorq    %r9, %r9                /* i    = 0           */
        movq    %r13, %rdi              /* row  = A           */
.L1row:
        cmpq    %r12, %r9
        jge     .L1done

        vbroadcastsd (%r14,%r9,8), %ymm2        /* u1[i] */
        vbroadcastsd (%rbx,%r9,8), %ymm3        /* u2[i] */

        xorq    %rsi, %rsi              /* column offset = 0 */
        movq    -56(%rbp), %rdx
        testq   %rdx, %rdx
        jz      .L1tail
.L1vec:
        vmovupd (%rdi,%rsi), %ymm0
        vmovupd 32(%rdi,%rsi), %ymm1

        vmovupd (%r15,%rsi), %ymm4              /* v1[j..j+3] */
        vmovupd 32(%r15,%rsi), %ymm5            /* v1[j+4..]  */
        vmulpd  %ymm2, %ymm4, %ymm4
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1

        vmovupd (%r8,%rsi), %ymm4               /* v2[j..j+3] */
        vmovupd 32(%r8,%rsi), %ymm5             /* v2[j+4..]  */
        vmulpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1

        vmovupd %ymm0, (%rdi,%rsi)
        vmovupd %ymm1, 32(%rdi,%rsi)

        addq    $64, %rsi
        cmpq    %rdx, %rsi
        jb      .L1vec

.L1tail:
        movq    -48(%rbp), %rdx
.L1tailloop:
        cmpq    %rdx, %rsi
        jge     .L1next
        vmovsd  (%r15,%rsi), %xmm4
        vmovsd  (%r8,%rsi), %xmm5
        vmulsd  %xmm4, %xmm2, %xmm4             /* u1[i]*v1[j] */
        vmulsd  %xmm5, %xmm3, %xmm5             /* u2[i]*v2[j] */
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  (%rdi,%rsi), %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi,%rsi)
        addq    $8, %rsi
        jmp     .L1tailloop

.L1next:
        incq    %r9                             /* i++         */
        movq    -48(%rbp), %rdx
        addq    %rdx, %rdi                      /* next row    */
        jmp     .L1row
.L1done:

        /* ==================================================================
         * Phase 2:  x[j] += beta * A[i][j] * y[i]   (x += beta * A^T * y)
         *   r9 = i,  rdi = row pointer,  rsi = column byte offset,
         *   rdx = byte limit,  rcx = x,  r10 = y
         * ================================================================== */
        vbroadcastsd -72(%rbp), %ymm15          /* beta */
        movq    24(%rbp), %rcx                  /* x    */
        movq    32(%rbp), %r10                  /* y    */
        xorq    %r9, %r9                        /* i    */
        movq    %r13, %rdi                      /* row  */
.L2row:
        cmpq    %r12, %r9
        jge     .L2done

        vbroadcastsd (%r10,%r9,8), %ymm2        /* y[i]           */
        vmulpd  %ymm15, %ymm2, %ymm2            /* c = beta*y[i]  */

        xorq    %rsi, %rsi
        movq    -56(%rbp), %rdx
        testq   %rdx, %rdx
        jz      .L2tail
.L2vec:
        vmovupd (%rdi,%rsi), %ymm0
        vmovupd 32(%rdi,%rsi), %ymm1
        vmulpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%rcx,%rsi), %ymm0, %ymm0
        vaddpd  32(%rcx,%rsi), %ymm1, %ymm1
        vmovupd %ymm0, (%rcx,%rsi)
        vmovupd %ymm1, 32(%rcx,%rsi)
        addq    $64, %rsi
        cmpq    %rdx, %rsi
        jb      .L2vec

.L2tail:
        movq    -48(%rbp), %rdx
.L2tailloop:
        cmpq    %rdx, %rsi
        jge     .L2next
        vmovsd  (%rdi,%rsi), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0             /* c * A[i][j] */
        vmovsd  (%rcx,%rsi), %xmm4
        vaddsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%rsi)
        addq    $8, %rsi
        jmp     .L2tailloop

.L2next:
        incq    %r9
        movq    -48(%rbp), %rdx
        addq    %rdx, %rdi
        jmp     .L2row
.L2done:

        /* ==================================================================
         * Phase 3:  x[i] += z[i]
         *   rcx = x,  r8 = z,  rsi = byte offset,  rdx = byte limit
         * ================================================================== */
        movq    24(%rbp), %rcx                  /* x */
        movq    40(%rbp), %r8                   /* z */
        xorq    %rsi, %rsi
        movq    -56(%rbp), %rdx
        testq   %rdx, %rdx
        jz      .L3tail
.L3vec:
        vmovupd (%rcx,%rsi), %ymm0
        vmovupd 32(%rcx,%rsi), %ymm1
        vaddpd  (%r8,%rsi), %ymm0, %ymm0
        vaddpd  32(%r8,%rsi), %ymm1, %ymm1
        vmovupd %ymm0, (%rcx,%rsi)
        vmovupd %ymm1, 32(%rcx,%rsi)
        addq    $64, %rsi
        cmpq    %rdx, %rsi
        jb      .L3vec

.L3tail:
        movq    -48(%rbp), %rdx
.L3tailloop:
        cmpq    %rdx, %rsi
        jge     .L3done
        vmovsd  (%rcx,%rsi), %xmm0
        vaddsd  (%r8,%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rsi)
        addq    $8, %rsi
        jmp     .L3tailloop
.L3done:

        /* ==================================================================
         * Phase 4:  w[i] += alpha * sum_j A[i][j]*x[j]   (w += alpha * A * x)
         *   r9 = i,  rdi = row pointer,  rsi = column byte offset,
         *   rdx = byte limit,  rcx = x,  r11 = w
         * ================================================================== */
        vbroadcastsd -64(%rbp), %ymm15          /* alpha */
        movq    16(%rbp), %r11                  /* w     */
        movq    24(%rbp), %rcx                  /* x     */
        xorq    %r9, %r9
        movq    %r13, %rdi
.L4row:
        cmpq    %r12, %r9
        jge     .L4done

        vxorpd  %ymm0, %ymm0, %ymm0             /* vector accumulators */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2             /* scalar tail sum     */

        xorq    %rsi, %rsi
        movq    -56(%rbp), %rdx
        testq   %rdx, %rdx
        jz      .L4tail
.L4vec:
        vmovupd (%rdi,%rsi), %ymm4
        vmovupd 32(%rdi,%rsi), %ymm5
        vmovupd (%rcx,%rsi), %ymm6
        vmovupd 32(%rcx,%rsi), %ymm7
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $64, %rsi
        cmpq    %rdx, %rsi
        jb      .L4vec

.L4tail:
        movq    -48(%rbp), %rdx
.L4tailloop:
        cmpq    %rdx, %rsi
        jge     .L4red
        vmovsd  (%rdi,%rsi), %xmm4
        vmovsd  (%rcx,%rsi), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        addq    $8, %rsi
        jmp     .L4tailloop

.L4red:
        vaddpd      %ymm1, %ymm0, %ymm0         /* 8 partial sums */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0         /* 2 partials     */
        vunpckhpd   %xmm0, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0         /* total          */
        vaddsd      %xmm2, %xmm0, %xmm0         /* + scalar tail  */
        vmulsd      -64(%rbp), %xmm0, %xmm0     /* * alpha        */
        vaddsd      (%r11,%r9,8), %xmm0, %xmm0
        vmovsd      %xmm0, (%r11,%r9,8)

        incq        %r9
        movq        -48(%rbp), %rdx
        addq        %rdx, %rdi                  /* next row */
        jmp         .L4row
.L4done:

        /* ---- epilogue ------------------------------------------------ */
        vzeroupper
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
