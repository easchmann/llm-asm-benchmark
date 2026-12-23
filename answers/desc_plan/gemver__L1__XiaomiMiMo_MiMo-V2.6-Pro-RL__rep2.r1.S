/* ==========================================================================
 * gemver -- x86-64, System V AMD64 ABI, AT&T syntax, GNU as.
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * A is an n x n row-major matrix: element (i,j) = A[i*n + j].
 *
 *   for i,j:  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]   (left-to-right)
 *   for i:    x[i]    = x[i] + beta  * sum_j A[j][i]*y[j]
 *   for i:    x[i]    = x[i] + z[i]
 *   for i:    w[i]    = w[i] + alpha * sum_j A[i][j]*x[j]
 *
 * Register map (long lived):
 *   rbx = n, r10 = 8*n (row step), rbp = A, r12 = x, r13 = y, r14 = z, r15 = w
 *   xmm0 = alpha (never clobbered), xmm1 = beta (read only)
 *
 * Vector widths: AVX 256 bit (4 doubles), SSE/AVX 128 bit (2 doubles), scalar.
 * All memory access is unaligned; every load/store stays inside the arrays
 * (exact 4 / 2 / 1 tails), no AVX-512, no calls.
 *
 * Both reductions keep the order required by the specification, so the result
 * matches a plain double reference:
 *   - phase 2: every lane accumulates A[j][i]*y[j] in increasing j, the whole
 *              sum is multiplied by beta once and added to x[i];
 *   - phase 4: the row dot product is accumulated left-to-right in j and the
 *              completed sum is multiplied by alpha and added to w[i].
 * ======================================================================== */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = n                          */
        movq    %rsi, %rbp              /* rbp = A                          */
        movq    56(%rsp), %r15          /* r15 = w   (stack args shift 48)  */
        movq    64(%rsp), %r12          /* r12 = x                          */
        movq    72(%rsp), %r13          /* r13 = y                          */
        movq    80(%rsp), %r14          /* r14 = z                          */
        leaq    0(,%rbx,8), %r10        /* r10 = 8*n (row step)             */

        /* -----------------------------------------------------------------
         * Phase 1 : A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
         * On entry: rdx = u1, rcx = v1, r8 = u2, r9 = v2 (untouched until
         * this phase ends).
         * rdi = row index i, rax = column index j,
         * rsi = pointer to A[i][0] (advanced by r10 = 8n per row).
         * ----------------------------------------------------------------- */
        xorq    %rdi, %rdi              /* i = 0                            */
        movq    %rbp, %rsi              /* A row pointer                    */
.L1_rows:
        vbroadcastsd (%rdx,%rdi,8), %ymm10   /* ymm10 = u1[i]               */
        vbroadcastsd (%r8,%rdi,8),  %ymm11   /* ymm11 = u2[i]               */
        xorq    %rax, %rax                   /* j = 0                       */

.L1_8:                                  /* 8 columns at a time              */
        movq    %rbx, %r11
        subq    %rax, %r11              /* remaining columns                */
        cmpq    $8, %r11
        jb      .L1_4
        vmovupd 0(%rsi,%rax,8),  %ymm4
        vmovupd 32(%rsi,%rax,8), %ymm5
        vmovupd 0(%rcx,%rax,8),  %ymm2
        vmovupd 32(%rcx,%rax,8), %ymm3
        vmulpd  %ymm10, %ymm2, %ymm2
        vmulpd  %ymm10, %ymm3, %ymm3
        vmovupd 0(%r9,%rax,8),  %ymm6
        vmovupd 32(%r9,%rax,8), %ymm7
        vmulpd  %ymm11, %ymm6, %ymm6
        vmulpd  %ymm11, %ymm7, %ymm7
        vaddpd  %ymm2, %ymm4, %ymm4     /* A + u1*v1                       */
        vaddpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm4, %ymm4     /* (A + u1*v1) + u2*v2             */
        vaddpd  %ymm7, %ymm5, %ymm5
        vmovupd %ymm4, 0(%rsi,%rax,8)
        vmovupd %ymm5, 32(%rsi,%rax,8)
        addq    $8, %rax
        jmp     .L1_8

.L1_4:                                  /* 4 columns                        */
        cmpq    $4, %r11
        jb      .L1_2
        vmovupd 0(%rsi,%rax,8), %ymm4
        vmovupd 0(%rcx,%rax,8), %ymm2
        vmulpd  %ymm10, %ymm2, %ymm2
        vmovupd 0(%r9,%rax,8),  %ymm6
        vmulpd  %ymm11, %ymm6, %ymm6
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm4, 0(%rsi,%rax,8)
        addq    $4, %rax

.L1_2:                                  /* 2 columns                        */
        movq    %rbx, %r11
        subq    %rax, %r11
        cmpq    $2, %r11
        jb      .L1_1
        vmovupd 0(%rsi,%rax,8), %xmm4
        vmovupd 0(%rcx,%rax,8), %xmm2
        vmulpd  %xmm10, %xmm2, %xmm2
        vmovupd 0(%r9,%rax,8),  %xmm6
        vmulpd  %xmm11, %xmm6, %xmm6
        vaddpd  %xmm2, %xmm4, %xmm4
        vaddpd  %xmm6, %xmm4, %xmm4
        vmovupd %xmm4, 0(%rsi,%rax,8)
        addq    $2, %rax

.L1_1:                                  /* one column (0 or 1 left)         */
        cmpq    %rbx, %rax
        jae     .L1_next
        vmovsd  0(%rsi,%rax,8), %xmm4
        vmovsd  0(%rcx,%rax,8), %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vmovsd  0(%r9,%rax,8),  %xmm6
        vmulsd  %xmm11, %xmm6, %xmm6
        vaddsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm6, %xmm4, %xmm4
        vmovsd  %xmm4, 0(%rsi,%rax,8)

.L1_next:
        addq    %r10, %rsi              /* next row of A                    */
        incq    %rdi
        cmpq    %rbx, %rdi
        jb      .L1_rows

        /* -----------------------------------------------------------------
         * Phase 2 : x[i] += beta * sum_j A[j][i]*y[j]
         * Column tiles of 8 / 4 / 2 / 1; the inner loop runs over rows j so
         * that each accumulator lane receives its additions in increasing j.
         * rax = byte column offset, rsi = A tile ptr, r9 = x tile ptr,
         * rcx = y running ptr, rdi = row counter.
         * ----------------------------------------------------------------- */
        xorq    %rax, %rax

.L2_tile:
        movq    %r10, %r11
        subq    %rax, %r11              /* remaining columns (bytes)        */
        jz      .L2_done
        cmpq    $64, %r11
        jb      .L2_chk4

        /* ---- 8 columns : 2 accumulators of 4 lanes ---- */
        leaq    0(%rbp,%rax), %rsi
        leaq    0(%r12,%rax), %r9
        movq    %r13, %rcx
        movq    %rbx, %rdi
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
.L2_row8:
        vbroadcastsd (%rcx), %ymm4      /* y[j]                             */
        vmovupd 0(%rsi),  %ymm5
        vmovupd 32(%rsi), %ymm6
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    %r10, %rsi
        addq    $8, %rcx
        decq    %rdi
        jnz     .L2_row8
        vbroadcastsd %xmm1, %ymm8       /* beta                             */
        vmulpd  %ymm8, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm3, %ymm3
        vmovupd 0(%r9),  %ymm4
        vmovupd 32(%r9), %ymm5
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm5, %ymm5
        vmovupd %ymm4, 0(%r9)
        vmovupd %ymm5, 32(%r9)
        addq    $64, %rax
        jmp     .L2_tile

.L2_chk4:
        cmpq    $32, %r11
        jb      .L2_chk2

        /* ---- 4 columns ---- */
        leaq    0(%rbp,%rax), %rsi
        leaq    0(%r12,%rax), %r9
        movq    %r13, %rcx
        movq    %rbx, %rdi
        vxorpd  %ymm2, %ymm2, %ymm2
.L2_row4:
        vbroadcastsd (%rcx), %ymm4
        vmovupd 0(%rsi), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        addq    %r10, %rsi
        addq    $8, %rcx
        decq    %rdi
        jnz     .L2_row4
        vbroadcastsd %xmm1, %ymm8
        vmulpd  %ymm8, %ymm2, %ymm2
        vmovupd 0(%r9), %ymm4
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, 0(%r9)
        addq    $32, %rax

.L2_chk2:
        movq    %r10, %r11
        subq    %rax, %r11
        cmpq    $16, %r11
        jb      .L2_chk1

        /* ---- 2 columns ---- */
        leaq    0(%rbp,%rax), %rsi
        leaq    0(%r12,%rax), %r9
        movq    %r13, %rcx
        movq    %rbx, %rdi
        vxorpd  %xmm2, %xmm2, %xmm2
.L2_row2:
        vmovddup (%rcx), %xmm4          /* y[j] in both lanes               */
        vmovupd 0(%rsi), %xmm5
        vmulpd  %xmm4, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        addq    %r10, %rsi
        addq    $8, %rcx
        decq    %rdi
        jnz     .L2_row2
        vmovddup %xmm1, %xmm8           /* beta in both lanes               */
        vmulpd  %xmm8, %xmm2, %xmm2
        vmovupd 0(%r9), %xmm4
        vaddpd  %xmm2, %xmm4, %xmm4
        vmovupd %xmm4, 0(%r9)
        addq    $16, %rax

.L2_chk1:
        movq    %r10, %r11
        subq    %rax, %r11
        cmpq    $8, %r11
        jb      .L2_done

        /* ---- one column ---- */
        leaq    0(%rbp,%rax), %rsi
        leaq    0(%r12,%rax), %r9
        movq    %r13, %rcx
        movq    %rbx, %rdi
        vxorpd  %xmm2, %xmm2, %xmm2
.L2_row1:
        vmovsd  0(%rsi), %xmm5
        vmovsd  0(%rcx), %xmm4
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        addq    %r10, %rsi
        addq    $8, %rcx
        decq    %rdi
        jnz     .L2_row1
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  0(%r9), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, 0(%r9)

.L2_done:
        /* -----------------------------------------------------------------
         * Phase 3 : x[i] += z[i] ,  i = 0 .. n-1
         * (this phase must loop over all elements: 4-wide chunks, then 2,
         *  then 1 -- previously the 4-wide body ran only once.)
         * rsi = x pointer, rdx = z pointer, rdi = remaining element count.
         * ----------------------------------------------------------------- */
        movq    %r12, %rsi
        movq    %r14, %rdx
        movq    %rbx, %rdi
.L3_4:
        cmpq    $4, %rdi
        jb      .L3_2
        vmovupd (%rsi), %ymm4
        vmovupd (%rdx), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        jmp     .L3_4
.L3_2:
        cmpq    $2, %rdi
        jb      .L3_1
        vmovupd (%rsi), %xmm4
        vmovupd (%rdx), %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vmovupd %xmm4, (%rsi)
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rdi
.L3_1:
        testq   %rdi, %rdi
        jz      .L3_done
        vmovsd  (%rsi), %xmm4
        vmovsd  (%rdx), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi)
.L3_done:

        /* -----------------------------------------------------------------
         * Phase 4 : w[i] += alpha * sum_j A[i][j]*x[j]
         * Groups of 4 (then 2, then 1) rows, each with its own scalar
         * accumulator chain that adds over j in increasing order; x[j] is
         * loaded once per j and shared by the rows of the group.
         * rdi = row index i, rsi = row i pointer, r9 = j, xmm12..15 = sums.
         * ----------------------------------------------------------------- */
        xorq    %rdi, %rdi
        movq    %rbp, %rsi

.L4_4rows:
        movq    %rbx, %r11
        subq    %rdi, %r11
        cmpq    $4, %r11
        jb      .L4_2rows

        leaq    0(%rsi,%r10),    %rdx   /* row i+1                          */
        leaq    0(%rdx,%r10),    %rcx   /* row i+2                          */
        leaq    0(%rcx,%r10),    %r8    /* row i+3                          */
        vxorpd  %xmm12, %xmm12, %xmm12
        vxorpd  %xmm13, %xmm13, %xmm13
        vxorpd  %xmm14, %xmm14, %xmm14
        vxorpd  %xmm15, %xmm15, %xmm15
        xorq    %r9, %r9                /* j = 0                            */
.L4_j4:
        cmpq    %rbx, %r9
        jae     .L4_end4
        vmovsd  0(%r12,%r9,8), %xmm4    /* x[j]                             */
        vmovsd  0(%rsi,%r9,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm12, %xmm12
        vmovsd  0(%rdx,%r9,8), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm13, %xmm13
        vmovsd  0(%rcx,%r9,8), %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm14, %xmm14
        vmovsd  0(%r8,%r9,8),  %xmm8
        vmulsd  %xmm4, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm15, %xmm15
        incq    %r9
        jmp     .L4_j4
.L4_end4:
        vmulsd  %xmm0, %xmm12, %xmm12   /* alpha * sum                      */
        vmulsd  %xmm0, %xmm13, %xmm13
        vmulsd  %xmm0, %xmm14, %xmm14
        vmulsd  %xmm0, %xmm15, %xmm15
        vmovsd  0(%r15,%rdi,8),  %xmm5  /* w[i] + alpha * sum               */
        vaddsd  %xmm12, %xmm5, %xmm5
        vmovsd  %xmm5, 0(%r15,%rdi,8)
        vmovsd  8(%r15,%rdi,8),  %xmm6
        vaddsd  %xmm13, %xmm6, %xmm6
        vmovsd  %xmm6, 8(%r15,%rdi,8)
        vmovsd  16(%r15,%rdi,8), %xmm7
        vaddsd  %xmm14, %xmm7, %xmm7
        vmovsd  %xmm7, 16(%r15,%rdi,8)
        vmovsd  24(%r15,%rdi,8), %xmm8
        vaddsd  %xmm15, %xmm8, %xmm8
        vmovsd  %xmm8, 24(%r15,%rdi,8)

        addq    $4, %rdi
        leaq    0(%rsi,%r10,4), %rsi
        jmp     .L4_4rows

.L4_2rows:
        cmpq    $2, %r11
        jb      .L4_1row
        leaq    0(%rsi,%r10), %rdx
        vxorpd  %xmm12, %xmm12, %xmm12
        vxorpd  %xmm13, %xmm13, %xmm13
        xorq    %r9, %r9
.L4_j2:
        cmpq    %rbx, %r9
        jae     .L4_end2
        vmovsd  0(%r12,%r9,8), %xmm4
        vmovsd  0(%rsi,%r9,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm12, %xmm12
        vmovsd  0(%rdx,%r9,8), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm13, %xmm13
        incq    %r9
        jmp     .L4_j2
.L4_end2:
        vmulsd  %xmm0, %xmm12, %xmm12
        vmulsd  %xmm0, %xmm13, %xmm13
        vmovsd  0(%r15,%rdi,8), %xmm5
        vaddsd  %xmm12, %xmm5, %xmm5
        vmovsd  %xmm5, 0(%r15,%rdi,8)
        vmovsd  8(%r15,%rdi,8), %xmm6
        vaddsd  %xmm13, %xmm6, %xmm6
        vmovsd  %xmm6, 8(%r15,%rdi,8)
        addq    $2, %rdi
        leaq    0(%rsi,%r10,2), %rsi

.L4_1row:
        cmpq    %rbx, %rdi
        jae     .L4_done
        vxorpd  %xmm12, %xmm12, %xmm12
        xorq    %r9, %r9
.L4_j1:
        cmpq    %rbx, %r9
        jae     .L4_end1
        vmovsd  0(%r12,%r9,8), %xmm4
        vmovsd  0(%rsi,%r9,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm12, %xmm12
        incq    %r9
        jmp     .L4_j1
.L4_end1:
        vmulsd  %xmm0, %xmm12, %xmm12
        vmovsd  0(%r15,%rdi,8), %xmm5
        vaddsd  %xmm12, %xmm5, %xmm5
        vmovsd  %xmm5, 0(%r15,%rdi,8)

.L4_done:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
