/*
 * gemver  --  x86-64 assembly (System V AMD64 ABI, GNU assembler, AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z);
 *
 * A is an n x n row-major matrix (element (i,j) lives at A[i*n + j]).
 * u1, v1, u2, v2, w, x, y, z are vectors of length n.  A, w and x are
 * read/updated; no two arrays overlap; n >= 1.
 *
 * Computation
 * ----------
 *   Phase 1 :  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   Phase 2 :  x[j]    += beta * A[i][j] * y[i]     for all i, j
 *   Phase 3 :  x[i]    += z[i]
 *   Phase 4 :  w[i]    += alpha * sum_j A[i][j]*x[j]
 *
 * Implementation notes
 * --------------------
 *   Only AVX / AVX2 instructions (256-bit, 4 doubles per vector) are used;
 *   no FMA, no AVX-512, no function calls.  The inner loops run 8 doubles
 *   per iteration (2 ymm vectors); the remainder (0 .. 7 elements) is done
 *   with scalar SSE ops.  Unaligned loads/stores (vmovupd) are used so no
 *   particular alignment of the arrays is required.
 */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp

        /* ---- argument / register map --------------------------------
         *   r12 = n          r13 = A    r14 = u1   r15 = v1
         *   rbx = u2         rsi = v2   rdi = w    rdx = x
         *   rcx = y          r8  = z
         *   -8(%rbp)  = s  = 8*n             (bytes of one matrix row)
         *   -16(%rbp) = bv = 8*(n & ~7)      (byte limit of the 8-wide loop)
         *   -24(%rbp) = alpha                -32(%rbp) = beta
         *   rax = row index, r9 = row pointer, r10 = column byte offset,
         *   r11 = scratch limit
         * ------------------------------------------------------------- */
        movq    %rdi, %r12              /* n    */
        movq    %rsi, %r13              /* A    */
        movq    %rdx, %r14              /* u1   */
        movq    %rcx, %r15              /* v1   */
        movq    %r8,  %rbx              /* u2   */
        movq    %r9,  %rsi              /* v2   */
        movq    16(%rbp), %rdi          /* w    */
        movq    24(%rbp), %rdx          /* x    */
        movq    32(%rbp), %rcx          /* y    */
        movq    40(%rbp), %r8           /* z    */

        vmovsd  %xmm0, -24(%rbp)        /* alpha */
        vmovsd  %xmm1, -32(%rbp)        /* beta  */

        leaq    (,%r12,8), %r11         /* s = 8*n          */
        movq    %r11, -8(%rbp)
        andq    $-64, %r11              /* 8*(n & ~7)       */
        movq    %r11, -16(%rbp)

/* =====================================================================
 *  Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ===================================================================== */
        xorq    %rax, %rax              /* i = 0            */
        movq    %r13, %r9               /* row pointer = A  */
.L1row:
        cmpq    %r12, %rax
        jge     .L1done

        vbroadcastsd (%r14,%rax,8), %ymm2      /* u1[i]  */
        vbroadcastsd (%rbx,%rax,8), %ymm3      /* u2[i]  */

        xorq    %r10, %r10
        movq    -16(%rbp), %r11
        testq   %r11, %r11
        jz      .L1tail
.L1vec:
        vmovupd (%r9,%r10), %ymm0
        vmovupd 32(%r9,%r10), %ymm1
        vmovupd (%r15,%r10), %ymm4              /* v1[j..j+3]   */
        vmovupd 32(%r15,%r10), %ymm5            /* v1[j+4..]    */
        vmulpd  %ymm2, %ymm4, %ymm4
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd (%rsi,%r10), %ymm4              /* v2[j..j+3]   */
        vmovupd 32(%rsi,%r10), %ymm5
        vmulpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd %ymm0, (%r9,%r10)
        vmovupd %ymm1, 32(%r9,%r10)
        addq    $64, %r10
        cmpq    %r11, %r10
        jb      .L1vec

.L1tail:
        movq    -8(%rbp), %r11
.L1tailloop:
        cmpq    %r11, %r10
        jge     .L1next
        vmovsd  (%r15,%r10), %xmm4
        vmovsd  (%rsi,%r10), %xmm5
        vmulsd  %xmm4, %xmm2, %xmm4             /* u1[i]*v1[j]  */
        vmulsd  %xmm5, %xmm3, %xmm5             /* u2[i]*v2[j]  */
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  (%r9,%r10), %xmm4, %xmm4
        vmovsd  %xmm4, (%r9,%r10)
        addq    $8, %r10
        jmp     .L1tailloop
.L1next:
        addq    $8, %rax                        /* next row index     */
        addq    -8(%rbp), %r9                   /* next row pointer   */
        jmp     .L1row
.L1done:

/* =====================================================================
 *  Phase 2:  x[j] += beta * A[i][j] * y[i]   (x += beta * A^T * y)
 * ===================================================================== */
        vbroadcastsd -32(%rbp), %ymm15          /* beta */
        xorq    %rax, %rax
        movq    %r13, %r9
.L2row:
        cmpq    %r12, %rax
        jge     .L2done

        vbroadcastsd (%rcx,%rax,8), %ymm2       /* y[i]          */
        vmulpd  %ymm15, %ymm2, %ymm2            /* c = beta*y[i] */

        xorq    %r10, %r10
        movq    -16(%rbp), %r11
        testq   %r11, %r11
        jz      .L2tail
.L2vec:
        vmovupd (%r9,%r10), %ymm0
        vmovupd 32(%r9,%r10), %ymm1
        vmulpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%rdx,%r10), %ymm0, %ymm0
        vaddpd  32(%rdx,%r10), %ymm1, %ymm1
        vmovupd %ymm0, (%rdx,%r10)
        vmovupd %ymm1, 32(%rdx,%r10)
        addq    $64, %r10
        cmpq    %r11, %r10
        jb      .L2vec

.L2tail:
        movq    -8(%rbp), %r11
.L2tailloop:
        cmpq    %r11, %r10
        jge     .L2next
        vmovsd  (%r9,%r10), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0             /* c * A[i][j]   */
        vmovsd  (%rdx,%r10), %xmm4
        vaddsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx,%r10)
        addq    $8, %r10
        jmp     .L2tailloop
.L2next:
        addq    $8, %rax
        addq    -8(%rbp), %r9
        jmp     .L2row
.L2done:

/* =====================================================================
 *  Phase 3:  x[i] += z[i]
 * ===================================================================== */
        xorq    %r10, %r10
        movq    -16(%rbp), %r11
        testq   %r11, %r11
        jz      .L3tail
.L3vec:
        vmovupd (%rdx,%r10), %ymm0
        vmovupd 32(%rdx,%r10), %ymm1
        vaddpd  (%r8,%r10), %ymm0, %ymm0
        vaddpd  32(%r8,%r10), %ymm1, %ymm1
        vmovupd %ymm0, (%rdx,%r10)
        vmovupd %ymm1, 32(%rdx,%r10)
        addq    $64, %r10
        cmpq    %r11, %r10
        jb      .L3vec
.L3tail:
        movq    -8(%rbp), %r11
.L3tailloop:
        cmpq    %r11, %r10
        jge     .L3done
        vmovsd  (%rdx,%r10), %xmm0
        vaddsd  (%r8,%r10), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%r10)
        addq    $8, %r10
        jmp     .L3tailloop
.L3done:

/* =====================================================================
 *  Phase 4:  w[i] += alpha * sum_j A[i][j] * x[j]   (w += alpha * A * x)
 * ===================================================================== */
        vbroadcastsd -24(%rbp), %ymm15          /* alpha */
        xorq    %rax, %rax
        movq    %r13, %r9
.L4row:
        cmpq    %r12, %rax
        jge     .L4done

        vxorpd  %ymm0, %ymm0, %ymm0             /* vector accumulators */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm2, %xmm2, %xmm2             /* scalar tail sum     */

        xorq    %r10, %r10
        movq    -16(%rbp), %r11
        testq   %r11, %r11
        jz      .L4tail
.L4vec:
        vmovupd (%r9,%r10), %ymm4
        vmovupd 32(%r9,%r10), %ymm5
        vmovupd (%rdx,%r10), %ymm6
        vmovupd 32(%rdx,%r10), %ymm7
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $64, %r10
        cmpq    %r11, %r10
        jb      .L4vec

.L4tail:
        movq    -8(%rbp), %r11
.L4tailloop:
        cmpq    %r11, %r10
        jge     .L4red
        vmovsd  (%r9,%r10), %xmm4
        vmovsd  (%rdx,%r10), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        addq    $8, %r10
        jmp     .L4tailloop

.L4red:
        vaddpd      %ymm1, %ymm0, %ymm0         /* 8 partial sums */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0         /* 2 partials     */
        vunpckhpd   %xmm0, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0         /* total          */
        vaddsd      %xmm2, %xmm0, %xmm0         /* + tail sum     */
        vmulsd      -24(%rbp), %xmm0, %xmm0     /* * alpha        */
        vaddsd      (%rdi,%rax,8), %xmm0, %xmm0
        vmovsd      %xmm0, (%rdi,%rax,8)
        addq    $8, %rax
        addq    -8(%rbp), %r9
        jmp     .L4row

.L4done:
        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
