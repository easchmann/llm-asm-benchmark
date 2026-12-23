/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   tmp = alpha * A * B        (ni x nk) * (nk x nj)
 *   D   = beta  * D + tmp * C  (ni x nj) * (nj x nl)
 *
 * All matrices are row major: element (i,j) of a matrix with c columns is
 * at index i*c + j.
 *
 * System V AMD64 entry state:
 *   %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
 *   %xmm0 = alpha, %xmm1 = beta
 *   %r8 = tmp, %r9 = A
 *   8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
 *
 * Only SSE2 / AVX / AVX2 instructions are used.  No calls are made.
 *
 * Floating point: every element accumulates its products in exactly the
 * order the reference C code uses (k increasing), and the product is formed
 * as (alpha * A[i,k]) * B[k,j] resp. tmp[i,k] * C[k,j], so the results are
 * bit-identical to the C code.
 *
 * Register map during the whole function:
 *   %r15 = ni, %r14 = nj, %r13 = nk, %r12 = nl, %rbp = tmp base
 *   %ymm10 = alpha broadcast, %ymm11 = beta broadcast
 *
 * Phase 1 (tmp = alpha*A*B) uses:
 *   %rax = 8*nj (stride of rows of B and tmp), %rbx = B base,
 *   %r8 = i counter, %r9 = A row pointer, %r10 = tmp pointer (rows, then cols),
 *   %r11 = B block pointer (kept in lock step with %r10),
 *   %rdx = end of the current tmp row,
 *   %rcx = byte remainder / k counter, %rsi = A[k] pointer, %rdi = B[k,*] pointer
 *
 * Phase 2 (D = beta*D + tmp*C) uses:
 *   %rax = 8*nl, %rbx = C base, %r8 = i counter, %rdi = tmp row pointer,
 *   %r10 = D pointer (rows, then cols), %r11 = C block pointer,
 *   %rdx = end of the current D row, %rcx = byte remainder / k counter,
 *   %rsi = tmp[i,k] pointer, %r9 = C[k,*] pointer
 */

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* after 6 pushes: 56(%rsp) = B, 64(%rsp) = C, 72(%rsp) = D */

        movq    %rdi, %r15              /* ni */
        movq    %rsi, %r14              /* nj */
        movq    %rdx, %r13              /* nk */
        movq    %rcx, %r12              /* nl */

        vbroadcastsd %xmm0, %ymm10      /* alpha in all 4 lanes */
        vbroadcastsd %xmm1, %ymm11      /* beta  in all 4 lanes */

        movq    %r8,  %rbp              /* tmp base */
        /* %r9 already holds A */
        movq    56(%rsp), %rbx          /* B base */

        movq    %r14, %rax
        shlq    $3, %rax                /* rax = 8*nj */

        /* ---------------- phase 1: tmp = alpha * A * B ---------------- */
        testq   %r15, %r15
        jz      .Lphase2
        movq    %r15, %r8               /* i counter = ni */
        movq    %rbp, %r10              /* tmp pointer = first row */

.L1_i:
        leaq    (%r10,%rax), %rdx       /* end of tmp row i */
        movq    %rbx, %r11              /* B block pointer for this row */

        /* --- 8 columns at a time (2 accumulators) --- */
.L1_j8:
        movq    %rdx, %rcx
        subq    %r10, %rcx              /* remaining bytes in the row */
        cmpq    $64, %rcx
        jb      .L1_j4
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc for columns j .. j+3 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc for columns j+4 .. j+7 */
        movq    %r9,  %rsi              /* A[i,0] */
        movq    %r13, %rcx              /* k counter = nk */
        movq    %r11, %rdi              /* B[0,j] */
        testq   %rcx, %rcx
        jz      .L1_j8_st
.L1_j8_k:
        vbroadcastsd (%rsi), %ymm3      /* A[i,k] -> 4 lanes */
        addq    $8, %rsi
        vmulpd  %ymm10, %ymm3, %ymm3    /* t = alpha * A[i,k] */
        vmovupd (%rdi), %ymm4           /* B[k, j .. j+3]   */
        vmovupd 32(%rdi), %ymm5         /* B[k, j+4 .. j+7] */
        addq    %rax, %rdi              /* next row of B */
        vmulpd  %ymm4, %ymm3, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm3, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        decq    %rcx
        jnz     .L1_j8_k
.L1_j8_st:
        vmovupd %ymm0, (%r10)
        vmovupd %ymm1, 32(%r10)
        addq    $64, %r10
        addq    $64, %r11
        jmp     .L1_j8

        /* --- 4 columns --- */
.L1_j4:
        cmpq    $32, %rcx
        jb      .L1_tail
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r9,  %rsi
        movq    %r13, %rcx
        movq    %r11, %rdi
        testq   %rcx, %rcx
        jz      .L1_j4_st
.L1_j4_k:
        vbroadcastsd (%rsi), %ymm3
        addq    $8, %rsi
        vmulpd  %ymm10, %ymm3, %ymm3
        vmovupd (%rdi), %ymm4
        addq    %rax, %rdi
        vmulpd  %ymm4, %ymm3, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        decq    %rcx
        jnz     .L1_j4_k
.L1_j4_st:
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        addq    $32, %r11

        /* --- 1 .. 3 remaining columns, scalar --- */
.L1_tail:
        cmpq    %r10, %rdx
        jbe     .L1_next
.L1_tail_l:
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r9,  %rsi
        movq    %r13, %rcx
        movq    %r11, %rdi
        testq   %rcx, %rcx
        jz      .L1_tail_st
.L1_tail_k:
        vmovsd  (%rsi), %xmm3
        addq    $8, %rsi
        vmulsd  %xmm10, %xmm3, %xmm3    /* alpha * A[i,k] */
        vmovsd  (%rdi), %xmm4
        addq    %rax, %rdi
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        decq    %rcx
        jnz     .L1_tail_k
.L1_tail_st:
        vmovsd  %xmm0, (%r10)
        addq    $8, %r10
        addq    $8, %r11
        cmpq    %r10, %rdx
        ja      .L1_tail_l

.L1_next:
        leaq    (%r9,%r13,8), %r9       /* A += nk */
        decq    %r8
        jnz     .L1_i

        /* ---------------- phase 2: D = beta*D + tmp*C ---------------- */
.Lphase2:
        movq    64(%rsp), %rbx          /* C base */
        movq    %r12, %rax
        shlq    $3, %rax                /* rax = 8*nl */
        testq   %r15, %r15
        jz      .Ldone
        movq    72(%rsp), %r10          /* D pointer */
        movq    %r15, %r8               /* i counter = ni */
        movq    %rbp, %rdi              /* tmp row pointer */

.L2_i:
        leaq    (%r10,%rax), %rdx       /* end of D row i */
        movq    %rbx, %r11              /* C block pointer for this row */

        /* --- 8 columns at a time --- */
.L2_j8:
        movq    %rdx, %rcx
        subq    %r10, %rcx              /* remaining bytes in the row */
        cmpq    $64, %rcx
        jb      .L2_j4
        vmovupd (%r10), %ymm0           /* D[i, j .. j+3]   */
        vmovupd 32(%r10), %ymm1         /* D[i, j+4 .. j+7] */
        vmulpd  %ymm11, %ymm0, %ymm0    /* *= beta */
        vmulpd  %ymm11, %ymm1, %ymm1
        movq    %rdi, %rsi              /* tmp[i,0] */
        movq    %r14, %rcx              /* k counter = nj */
        movq    %r11, %r9               /* C[0,j] */
        testq   %rcx, %rcx
        jz      .L2_j8_st
.L2_j8_k:
        vbroadcastsd (%rsi), %ymm3      /* tmp[i,k] -> 4 lanes */
        addq    $8, %rsi
        vmovupd (%r9), %ymm4            /* C[k, j .. j+3]   */
        vmovupd 32(%r9), %ymm5          /* C[k, j+4 .. j+7] */
        addq    %rax, %r9               /* next row of C */
        vmulpd  %ymm4, %ymm3, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm3, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        decq    %rcx
        jnz     .L2_j8_k
.L2_j8_st:
        vmovupd %ymm0, (%r10)
        vmovupd %ymm1, 32(%r10)
        addq    $64, %r10
        addq    $64, %r11
        jmp     .L2_j8

        /* --- 4 columns --- */
.L2_j4:
        cmpq    $32, %rcx
        jb      .L2_tail
        vmovupd (%r10), %ymm0
        vmulpd  %ymm11, %ymm0, %ymm0
        movq    %rdi, %rsi
        movq    %r14, %rcx
        movq    %r11, %r9
        testq   %rcx, %rcx
        jz      .L2_j4_st
.L2_j4_k:
        vbroadcastsd (%rsi), %ymm3
        addq    $8, %rsi
        vmovupd (%r9), %ymm4
        addq    %rax, %r9
        vmulpd  %ymm4, %ymm3, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        decq    %rcx
        jnz     .L2_j4_k
.L2_j4_st:
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        addq    $32, %r11

        /* --- 1 .. 3 remaining columns, scalar --- */
.L2_tail:
        cmpq    %r10, %rdx
        jbe     .L2_next
.L2_tail_l:
        vmovsd  (%r10), %xmm0
        vmulsd  %xmm11, %xmm0, %xmm0    /* D * beta */
        movq    %rdi, %rsi
        movq    %r14, %rcx
        movq    %r11, %r9
        testq   %rcx, %rcx
        jz      .L2_tail_st
.L2_tail_k:
        vmovsd  (%rsi), %xmm3
        addq    $8, %rsi
        vmovsd  (%r9), %xmm4
        addq    %rax, %r9
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        decq    %rcx
        jnz     .L2_tail_k
.L2_tail_st:
        vmovsd  %xmm0, (%r10)
        addq    $8, %r10
        addq    $8, %r11
        cmpq    %r10, %rdx
        ja      .L2_tail_l

.L2_next:
        leaq    (%rdi,%r14,8), %rdi     /* tmp += nj */
        decq    %r8
        jnz     .L2_i

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
