/*
 * mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
 *
 * System V AMD64 ABI entry state:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8 = tmp, r9 = A
 *   8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
 *
 * Semantics (row-major storage):
 *   tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
 *   D[i][j]   = beta  * D[i][j] + sum_{k=0}^{nj-1} tmp[i][k] * C[k][j]
 *
 * Strategy: cache friendly "k outer / j inner" rank-1 updates so that B and C
 * are always swept sequentially in memory, with the j loops vectorised over
 * 4 doubles (AVX/AVX2) and a scalar tail.  Separate mul/add (never FMA) is used
 * so the per-element operation sequence matches the plain reference formula.
 *
 * Register map:
 *   persistent : r12 = ni, r13 = nj, r14 = nk, r15 = nl
 *                rbx = B, rbp = C, rax = D, r9 = tmp base
 *                xmm0 = alpha, xmm1 = beta (never clobbered)
 *   stage 1    : rdi = tmp row, rsi = A element pointer, rdx = B row,
 *                rcx = k counter, r10 = i counter, r11 = j index,
 *                r8 = nj & ~3 (vector limit)
 *   stage 2    : rdi = D row,  rsi = tmp row, rdx = C row,
 *                rcx = k counter, r10 = i counter, r11 = j index,
 *                r8 = nl & ~3 (vector limit)
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        /* ---- prologue: save callee-saved registers ---- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack arguments moved down by 6*8 = 48 bytes */
        movq    56(%rsp), %rbx            /* B  */
        movq    64(%rsp), %rbp            /* C  */
        movq    72(%rsp), %rax            /* D  */

        movq    %rdi, %r12                /* ni */
        movq    %rsi, %r13                /* nj */
        movq    %rdx, %r14                /* nk */
        movq    %rcx, %r15                /* nl */

        movq    %r9,  %rsi                /* A walking pointer          */
        movq    %r8,  %rdi                /* tmp row pointer (stage 1)  */
        movq    %r8,  %r9                 /* tmp base (needed in stage 2) */

        movq    %r13, %r8
        andq    $-4,  %r8                 /* vector limit = nj & ~3     */

        vbroadcastsd %xmm0, %ymm7         /* ymm7 = alpha, alpha, alpha, alpha */

        movq    %r12, %r10
        testq   %r10, %r10
        jle     .L_stage2

        /* ================================================================
         * stage 1 :  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
         * ================================================================ */
.L_row1:

        /* ---- zero the tmp row ---- */
        vpxor   %ymm3, %ymm3, %ymm3
        xorq    %r11, %r11
        testq   %r8, %r8
        jz      .L1_zero_tail
.L1_zero_vec:
        vmovupd %ymm3, (%rdi,%r11,8)
        addq    $4, %r11
        cmpq    %r8, %r11
        jb      .L1_zero_vec
.L1_zero_tail:
        cmpq    %r13, %r11
        jae     .L1_zero_done
.L1_zero_s:
        movq    $0, (%rdi,%r11,8)
        addq    $1, %r11
        cmpq    %r13, %r11
        jb      .L1_zero_s
.L1_zero_done:

        /* ---- tmp[i][j] += sum_k A[i][k] * B[k][j] (k increasing) ---- */
        movq    %rbx, %rdx                /* brow = B                  */
        movq    %r14, %rcx                /* k counter = nk            */
.L1_k:
        vmovsd  (%rsi), %xmm2             /* a = A[i][k]               */
        vbroadcastsd %xmm2, %ymm4
        xorq    %r11, %r11
        testq   %r8, %r8
        jz      .L1_k_tail
.L1_k_vec:
        vmovupd (%rdx,%r11,8), %ymm3
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  (%rdi,%r11,8), %ymm3, %ymm3
        vmovupd %ymm3, (%rdi,%r11,8)
        addq    $4, %r11
        cmpq    %r8, %r11
        jb      .L1_k_vec
.L1_k_tail:
        cmpq    %r13, %r11
        jae     .L1_k_done
.L1_k_s:
        vmovsd  (%rdx,%r11,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%rdi,%r11,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rdi,%r11,8)
        addq    $1, %r11
        cmpq    %r13, %r11
        jb      .L1_k_s
.L1_k_done:
        addq    $8, %rsi                  /* A[i][k+1] (rows contiguous) */
        leaq    (%rdx,%r13,8), %rdx       /* B[k+1][*]                 */
        subq    $1, %rcx
        jg      .L1_k

        /* ---- tmp row *= alpha ---- */
        xorq    %r11, %r11
        testq   %r8, %r8
        jz      .L1_scale_tail
.L1_scale_vec:
        vmovupd (%rdi,%r11,8), %ymm3
        vmulpd  %ymm7, %ymm3, %ymm3
        vmovupd %ymm3, (%rdi,%r11,8)
        addq    $4, %r11
        cmpq    %r8, %r11
        jb      .L1_scale_vec
.L1_scale_tail:
        cmpq    %r13, %r11
        jae     .L1_scale_done
.L1_scale_s:
        vmovsd  (%rdi,%r11,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdi,%r11,8)
        addq    $1, %r11
        cmpq    %r13, %r11
        jb      .L1_scale_s
.L1_scale_done:

        leaq    (%rdi,%r13,8), %rdi       /* next tmp row              */
        subq    $1, %r10
        jg      .L_row1

        /* ================================================================
         * stage 2 :  D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
         * ================================================================ */
.L_stage2:
        movq    %r15, %r8
        andq    $-4, %r8                  /* vector limit = nl & ~3    */
        vbroadcastsd %xmm1, %ymm7         /* ymm7 = beta x 4           */

        movq    %rax, %rdi                /* drow = D                  */
        movq    %r9,  %rsi                /* tmp row = tmp             */
        movq    %r12, %r10
        testq   %r10, %r10
        jle     .L_exit

.L_row2:

        /* ---- D row *= beta ---- */
        xorq    %r11, %r11
        testq   %r8, %r8
        jz      .L2_scale_tail
.L2_scale_vec:
        vmovupd (%rdi,%r11,8), %ymm3
        vmulpd  %ymm7, %ymm3, %ymm3
        vmovupd %ymm3, (%rdi,%r11,8)
        addq    $4, %r11
        cmpq    %r8, %r11
        jb      .L2_scale_vec
.L2_scale_tail:
        cmpq    %r15, %r11
        jae     .L2_scale_done
.L2_scale_s:
        vmovsd  (%rdi,%r11,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdi,%r11,8)
        addq    $1, %r11
        cmpq    %r15, %r11
        jb      .L2_scale_s
.L2_scale_done:

        /* ---- D[i][j] += sum_k tmp[i][k] * C[k][j] ---- */
        movq    %rbp, %rdx                /* crow = C                  */
        movq    %r13, %rcx                /* k counter = nj            */
.L2_k:
        vmovsd  (%rsi), %xmm2             /* t = tmp[i][k]             */
        vbroadcastsd %xmm2, %ymm4
        xorq    %r11, %r11
        testq   %r8, %r8
        jz      .L2_k_tail
.L2_k_vec:
        vmovupd (%rdx,%r11,8), %ymm3
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  (%rdi,%r11,8), %ymm3, %ymm3
        vmovupd %ymm3, (%rdi,%r11,8)
        addq    $4, %r11
        cmpq    %r8, %r11
        jb      .L2_k_vec
.L2_k_tail:
        cmpq    %r15, %r11
        jae     .L2_k_done
.L2_k_s:
        vmovsd  (%rdx,%r11,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%rdi,%r11,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rdi,%r11,8)
        addq    $1, %r11
        cmpq    %r15, %r11
        jb      .L2_k_s
.L2_k_done:
        addq    $8, %rsi                  /* tmp[i][k+1] (rows contiguous) */
        leaq    (%rdx,%r15,8), %rdx       /* C[k+1][*]                 */
        subq    $1, %rcx
        jg      .L2_k

        leaq    (%rdi,%r15,8), %rdi       /* next D row                */
        subq    $1, %r10
        jg      .L_row2

        /* ---- epilogue ---- */
.L_exit:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
