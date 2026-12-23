/*
 * gemver  (x86-64, System V AMD64 ABI, GNU assembler)
 *
 *   void gemver(long n, double alpha, double beta,
 *               double *A, const double *u1, const double *v1,
 *               const double *u2, const double *v2,
 *               double *w, double *x, const double *y, const double *z);
 *
 * A is n x n, row major; u1,v1,u2,v2,w,x,y,z have n elements.
 * Uses SSE2 / AVX / AVX2 only (no AVX-512, no calls).
 */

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
        subq    $8, %rsp

        /*
         * Entry state:
         *   rdi = n,  xmm0 = alpha, xmm1 = beta
         *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
         *   stack: 64(%rsp)=w  72(%rsp)=x  80(%rsp)=y  88(%rsp)=z
         *
         * Persistent registers:
         *   r12 = n, r13 = A, rbp = row stride (= 8*n)
         *   xmm14 = alpha, xmm15 = beta
         */
        movq    %rdi, %r12               /* n */
        movq    %rsi, %r13               /* A */
        movq    %r12, %rbp
        shlq    $3, %rbp                 /* stride = n * 8 */
        vmovapd %xmm0, %xmm14            /* alpha */
        vmovapd %xmm1, %xmm15            /* beta */

        /* ================================================================
         * 1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
         *    (outer product, rank 2 update, streamed by rows)
         * ================================================================ */
        movq    %rcx, %r14               /* v1 base */
        movq    %r9, %r15                /* v2 base */
        movq    %rdx, %r10               /* u1 (running) */
        movq    %r8, %r11                /* u2 (running) */
        movq    %r12, %rdx               /* rows remaining */
        movq    %r13, %rsi               /* A row pointer */

.L1_row:
        vbroadcastsd (%r10), %ymm1       /* ymm1 = u1[i] */
        vbroadcastsd (%r11), %ymm2       /* ymm2 = u2[i] */

        movq    %rsi, %rdi               /* A[i][j] */
        movq    %r14, %rax               /* v1[j] */
        movq    %r15, %rbx               /* v2[j] */
        movq    %r12, %rcx
        shrq    $2, %rcx                 /* n / 4 */
        je      .L1_tail

.L1_vec:
        vmovupd (%rax), %ymm3            /* v1[j..j+3] */
        vmulpd  %ymm1, %ymm3, %ymm3      /* * u1[i] */
        vmovupd (%rbx), %ymm4            /* v2[j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm4      /* * u2[i] */
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd (%rdi), %ymm4            /* A[i][j..j+3] */
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm3, (%rdi)
        addq    $32, %rdi
        addq    $32, %rax
        addq    $32, %rbx
        decq    %rcx
        jnz     .L1_vec

.L1_tail:
        movq    %r12, %rcx
        andq    $3, %rcx
        je      .L1_next
.L1_tail_loop:
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  (%rbx), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  (%rdi), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm3
        vmovsd  %xmm3, (%rdi)
        addq    $8, %rdi
        addq    $8, %rax
        addq    $8, %rbx
        decq    %rcx
        jnz     .L1_tail_loop

.L1_next:
        addq    %rbp, %rsi
        addq    $8, %r10
        addq    $8, %r11
        decq    %rdx
        jnz     .L1_row

        /* ================================================================
         * 2) x[i] += beta * A[j*n + i] * y[j]        (x += beta * A^T * y)
         *    outer-product style, 4 rows of A at a time
         * ================================================================ */
        vbroadcastsd %xmm15, %ymm0       /* ymm0 = beta */
        movq    72(%rsp), %r14           /* x */
        movq    80(%rsp), %r15           /* y (running) */
        movq    %r13, %rbx               /* A (running block base) */
        movq    %r12, %rdx
        shrq    $2, %rdx                 /* number of 4-row blocks */
        je      .L2_rowtail

.L2_block:
        vbroadcastsd (%r15), %ymm1
        vbroadcastsd 8(%r15), %ymm2
        vbroadcastsd 16(%r15), %ymm3
        vbroadcastsd 24(%r15), %ymm4
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm4, %ymm4

        movq    %rbx, %rax                /* row j+0 */
        leaq    (%rbx,%rbp,1), %rcx       /* row j+1 */
        leaq    (%rbx,%rbp,2), %rsi       /* row j+2 */
        leaq    (%rcx,%rbp,2), %rdi       /* row j+3 */

        movq    %r14, %r8                 /* x pointer */
        movq    %r12, %r9
        shrq    $2, %r9
        je      .L2_tail_cols

.L2_i:
        vmovupd (%r8), %ymm5
        vmovupd (%rax), %ymm6
        vmulpd  %ymm1, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd (%rcx), %ymm6
        vmulpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd (%rsi), %ymm6
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd (%rdi), %ymm6
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd %ymm5, (%r8)
        addq    $32, %r8
        addq    $32, %rax
        addq    $32, %rcx
        addq    $32, %rsi
        addq    $32, %rdi
        decq    %r9
        jnz     .L2_i

.L2_tail_cols:
        movq    %r12, %r10
        andq    $3, %r10
        je      .L2_block_end
.L2_tail_j:
        vmovsd  (%rax), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmovsd  (%rcx), %xmm6
        vmulsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  (%rsi), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  (%rdi), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  (%r8), %xmm6
        vaddsd  %xmm5, %xmm6, %xmm5
        vmovsd  %xmm5, (%r8)
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %r8
        decq    %r10
        jnz     .L2_tail_j

.L2_block_end:
        addq    $32, %r15                 /* y += 4 */
        leaq    (%rbx,%rbp,4), %rbx       /* A block += 4 rows */
        decq    %rdx
        jnz     .L2_block

        /* remaining rows of section 2 (0..3), one row at a time */
.L2_rowtail:
        movq    %r12, %rdx
        andq    $3, %rdx
        je      .L3_start

.L2_rowtail_row:
        vmovsd  (%r15), %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1      /* s = beta * y[row] */
        vbroadcastsd %xmm1, %ymm1
        movq    %rbx, %rax
        movq    %r14, %r8
        movq    %r12, %r9
        shrq    $2, %r9
        je      .L2_rowtail_cols
.L2_rowtail_i:
        vmovupd (%r8), %ymm5
        vmovupd (%rax), %ymm6
        vmulpd  %ymm1, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd %ymm5, (%r8)
        addq    $32, %r8
        addq    $32, %rax
        decq    %r9
        jnz     .L2_rowtail_i
.L2_rowtail_cols:
        movq    %r12, %r10
        andq    $3, %r10
        je      .L2_rowtail_next
.L2_rowtail_j:
        vmovsd  (%rax), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmovsd  (%r8), %xmm6
        vaddsd  %xmm5, %xmm6, %xmm5
        vmovsd  %xmm5, (%r8)
        addq    $8, %rax
        addq    $8, %r8
        decq    %r10
        jnz     .L2_rowtail_j
.L2_rowtail_next:
        addq    $8, %r15                  /* y++ */
        addq    %rbp, %rbx                /* next A row */
        decq    %rdx
        jnz     .L2_rowtail_row

        /* ================================================================
         * 3) x[i] += z[i]
         * ================================================================ */
.L3_start:
        movq    72(%rsp), %r14            /* x */
        movq    88(%rsp), %rax            /* z */
        movq    %r14, %rsi
        movq    %r12, %rdx
        movq    %rdx, %rcx
        shrq    $2, %rcx
        je      .L3_tail
.L3_vec:
        vmovupd (%rsi), %ymm1
        vmovupd (%rax), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rax
        decq    %rcx
        jnz     .L3_vec
.L3_tail:
        andq    $3, %rdx
        je      .L3_done
.L3_tail_loop:
        vmovsd  (%rsi), %xmm1
        vmovsd  (%rax), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rax
        decq    %rdx
        jnz     .L3_tail_loop
.L3_done:

        /* ================================================================
         * 4) w[i] += alpha * sum_j A[i][j] * x[j]   (row dot products)
         * ================================================================ */
        movq    64(%rsp), %r15            /* w */
        movq    72(%rsp), %r14            /* x */
        movq    %r13, %rbx                /* A block base */
        movq    %r12, %rdx
        shrq    $2, %rdx
        je      .L4_rowtail

.L4_block:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rbx, %rax
        leaq    (%rbx,%rbp,1), %rcx
        leaq    (%rbx,%rbp,2), %rsi
        leaq    (%rcx,%rbp,2), %rdi

        movq    %r14, %r8
        movq    %r12, %r9
        shrq    $2, %r9
        je      .L4_tail_cols

.L4_dot:
        vmovupd (%r8), %ymm4
        vmovupd (%rax), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd (%rcx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd (%rsi), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd (%rdi), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $32, %r8
        addq    $32, %rax
        addq    $32, %rcx
        addq    $32, %rsi
        addq    $32, %rdi
        decq    %r9
        jnz     .L4_dot

.L4_tail_cols:
        vxorpd  %xmm6, %xmm6, %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7
        vxorpd  %xmm8, %xmm8, %xmm8
        vxorpd  %xmm9, %xmm9, %xmm9
        movq    %r12, %r10
        andq    $3, %r10
        je      .L4_reduce
.L4_tail_j:
        vmovsd  (%r8), %xmm4
        vmovsd  (%rax), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  (%rcx), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7
        vmovsd  (%rsi), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm8, %xmm8
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm9, %xmm9
        addq    $8, %r8
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %r10
        jnz     .L4_tail_j

.L4_reduce:
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm0, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm0     /* sum of row 0 acc */
        vextractf128 $1, %ymm1, %xmm4
        vaddpd  %xmm1, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm1
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm2, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm2
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm3, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm3

        vaddsd  %xmm6, %xmm0, %xmm0     /* plus scalar tail parts */
        vaddsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm9, %xmm3, %xmm3

        vmulsd  %xmm14, %xmm0, %xmm0     /* scale by alpha */
        vmulsd  %xmm14, %xmm1, %xmm1
        vmulsd  %xmm14, %xmm2, %xmm2
        vmulsd  %xmm14, %xmm3, %xmm3

        vmovsd  (%r15), %xmm5
        vaddsd  %xmm0, %xmm5, %xmm5
        vmovsd  %xmm5, (%r15)
        vmovsd  8(%r15), %xmm5
        vaddsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r15)
        vmovsd  16(%r15), %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmovsd  %xmm5, 16(%r15)
        vmovsd  24(%r15), %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vmovsd  %xmm5, 24(%r15)

        addq    $32, %r15                /* w += 4 */
        leaq    (%rbx,%rbp,4), %rbx      /* A block += 4 rows */
        decq    %rdx
        jnz     .L4_block

        /* remaining rows of section 4 (0..3) */
.L4_rowtail:
        movq    %r12, %rdx
        andq    $3, %rdx
        je      .L4_done

.L4_row:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %xmm6, %xmm6, %xmm6
        movq    %rbx, %rax
        movq    %r14, %r8
        movq    %r12, %r9
        shrq    $2, %r9
        je      .L4_row_cols
.L4_row_dot:
        vmovupd (%r8), %ymm1
        vmovupd (%rax), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %r8
        decq    %r9
        jnz     .L4_row_dot
.L4_row_cols:
        movq    %r12, %r10
        andq    $3, %r10
        je      .L4_row_reduce
.L4_row_col:
        vmovsd  (%r8), %xmm1
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        addq    $8, %rax
        addq    $8, %r8
        decq    %r10
        jnz     .L4_row_col
.L4_row_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  (%r15), %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r15)
        addq    $8, %r15
        addq    %rbp, %rbx
        decq    %rdx
        jnz     .L4_row

.L4_done:
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
