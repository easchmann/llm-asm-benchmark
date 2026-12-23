/* ------------------------------------------------------------------------
 * mm2 -- row-major matrix multiply / update
 *
 *   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]      (A: ni x nk, B: nk x nj,
 *                                                      tmp: ni x nj)
 *   D[i][j]   = beta  * D[i][j]
 *                 + sum_k tmp[i][k] * C[k][j]        (C: nj x nl, D: ni x nl)
 *
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   stack args (in order): tmp, A, B, C, D
 *
 * Row i of an m x c matrix starts at base + i*c*8 bytes.
 *
 * The kernel is a rank-1 update ("axpy") over the last index, blocked in
 * i (8 output rows at a time) so that the long rows A/B/C/D/tmp stay hot
 * in the caches.  Vector work is done with 256-bit AVX (4 doubles) with
 * SSE2-sized (2 doubles) and scalar tails.  Only AVX/SSE2 instructions are
 * used, no calls are made, and all accumulation is done in increasing k
 * order exactly as written above.
 *
 * Register conventions used in the hot loops
 *   phase 1:  r8 = first tmp row of the i-block, r9 = first A row of the
 *             i-block, rsi = current B row, r11 = current tmp row,
 *             rdi = current &A[row][k], rdx = k, r13 = nj
 *   phase 2:  r8 = first tmp row of the i-block, r9 = first D row of the
 *             i-block, rsi = current C row, r11 = current D row,
 *             rdi = current &tmp[row][k], rdx = k, r15 = nl
 *   macros use rax, rcx and xmm/ymm 3..6 as scratch.
 * --------------------------------------------------------------------- */

        .text

/* --------------------------------------------------------------------
 * VSET dst[i] = acc * src[i]
 * VAXPY dst[i] += acc * src[i]
 *
 * operands:  dst, src, cnt (element count), n4, idx (integer scratch),
 *            yac (4-lane broadcast of acc), xac (2-lane broadcast),
 *            yt (256-bit scratch), xt (128-bit scratch)
 * dst/src are addressed as base + idx*8 and are not modified.
 * numeric labels 6..9 keep every expansion independent.
 * ------------------------------------------------------------------ */
        .macro  VSET  dst, src, cnt, n4, idx, yac, xac, yt, xt
        movq    \cnt, \n4
        andq    $-4, \n4
        xorq    \idx, \idx
        cmpq    \n4, \idx
        jge     7f
6:
        vmovupd (\src,\idx,8), \yt
        vmulpd  \yac, \yt, \yt
        vmovupd \yt, (\dst,\idx,8)
        addq    $4, \idx
        cmpq    \n4, \idx
        jl      6b
7:
        cmpq    \cnt, \idx
        jge     9f
        movq    \cnt, \n4
        subq    \idx, \n4
        cmpq    $2, \n4
        jl      8f
        vmovupd (\src,\idx,8), \xt
        vmulpd  \xac, \xt, \xt
        vmovupd \xt, (\dst,\idx,8)
        addq    $2, \idx
8:
        cmpq    \cnt, \idx
        jge     9f
        vmovsd  (\src,\idx,8), \xt
        vmulsd  \xac, \xt, \xt
        vmovsd  \xt, (\dst,\idx,8)
9:
        .endm

        .macro  VAXPY dst, src, cnt, n4, idx, yac, xac, yt, xt
        movq    \cnt, \n4
        andq    $-4, \n4
        xorq    \idx, \idx
        cmpq    \n4, \idx
        jge     7f
6:
        vmovupd (\src,\idx,8), \yt
        vmulpd  \yac, \yt, \yt
        vaddpd  (\dst,\idx,8), \yt, \yt
        vmovupd \yt, (\dst,\idx,8)
        addq    $4, \idx
        cmpq    \n4, \idx
        jl      6b
7:
        cmpq    \cnt, \idx
        jge     9f
        movq    \cnt, \n4
        subq    \idx, \n4
        cmpq    $2, \n4
        jl      8f
        vmovupd (\src,\idx,8), \xt
        vmulpd  \xac, \xt, \xt
        vaddpd  (\dst,\idx,8), \xt, \xt
        vmovupd \xt, (\dst,\idx,8)
        addq    $2, \idx
8:
        cmpq    \cnt, \idx
        jge     9f
        vmovsd  (\src,\idx,8), \xt
        vmulsd  \xac, \xt, \xt
        vaddsd  (\dst,\idx,8), \xt, \xt
        vmovsd  \xt, (\dst,\idx,8)
9:
        .endm

/* ------------------------------------------------------------------ */
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        /* frame: 0 alpha, 8 beta, 16 js=nj*8, 24 ks=nk*8, 32 ls=nl*8,
                 40 ni, 48 nblock, 56 rows-left-in-block              */
        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        movq    %rdi, 40(%rsp)

        movq    120(%rsp), %r8          /* tmp */
        movq    128(%rsp), %r9          /* A   */
        movq    136(%rsp), %rbx         /* B   */
        movq    144(%rsp), %rbp         /* C   */
        movq    %rsi, %r13              /* nj  */
        movq    %rdx, %r14              /* nk  */
        movq    %rcx, %r15              /* nl  */

        leaq    (,%r13,8), %rax
        movq    %rax, 16(%rsp)          /* js */
        leaq    (,%r14,8), %rax
        movq    %rax, 24(%rsp)          /* ks */
        leaq    (,%r15,8), %rax
        movq    %rax, 32(%rsp)          /* ls */

        /* ==========================================================
         * phase 1 : tmp = alpha * (A * B)
         * ========================================================== */
        xorq    %r12, %r12              /* i of first row of block */
.L1blk:
        cmpq    40(%rsp), %r12
        jge     .L1done
        movq    40(%rsp), %rax
        subq    %r12, %rax
        cmpq    $8, %rax
        jle     1f
        movq    $8, %rax
1:      movq    %rax, 48(%rsp)          /* nblock */
        addq    %rax, %r12

        movq    %rbx, %rsi              /* bPtr = B + k*js */
        xorq    %rdx, %rdx              /* k = 0 */

        /* k = 0 : tmp rows get their first product (no accumulation) */
        movq    %r8, %r11               /* tmp row */
        movq    %r9, %rdi               /* &A[row][0] */
        movq    48(%rsp), %rax
        movq    %rax, 56(%rsp)
.L1r0:
        vmovsd  (%rdi), %xmm3           /* A[row][0] */
        vmovddup %xmm3, %xmm4
        vinsertf128 $1, %xmm4, %ymm4, %ymm4
        VSET    %r11, %rsi, %r13, %rax, %rcx, %ymm4, %xmm4, %ymm5, %xmm6
        addq    16(%rsp), %r11
        addq    24(%rsp), %rdi
        decq    56(%rsp)
        jnz     .L1r0

        addq    16(%rsp), %rsi          /* bPtr -> B row 1 */
        movq    $1, %rdx
.L1k:
        cmpq    %r14, %rdx
        jge     .L1kend
        leaq    (%r9,%rdx,8), %rdi      /* &A[row][k] */
        movq    %r8, %r11
        movq    48(%rsp), %rax
        movq    %rax, 56(%rsp)
.L1r:
        vmovsd  (%rdi), %xmm3           /* A[row][k] */
        vmovddup %xmm3, %xmm4
        vinsertf128 $1, %xmm4, %ymm4, %ymm4
        VAXPY   %r11, %rsi, %r13, %rax, %rcx, %ymm4, %xmm4, %ymm5, %xmm6
        addq    16(%rsp), %r11
        addq    24(%rsp), %rdi
        decq    56(%rsp)
        jnz     .L1r
        addq    16(%rsp), %rsi          /* next B row */
        incq    %rdx
        jmp     .L1k
.L1kend:

        /* scale the finished rows of this block by alpha */
        vmovddup (%rsp), %xmm4
        vinsertf128 $1, %xmm4, %ymm4, %ymm4
        movq    %r8, %r11
        movq    48(%rsp), %rax
        movq    %rax, 56(%rsp)
.L1s:
        VSET    %r11, %r11, %r13, %rax, %rcx, %ymm4, %xmm4, %ymm5, %xmm6
        addq    16(%rsp), %r11
        decq    56(%rsp)
        jnz     .L1s

        movq    48(%rsp), %rax
        imulq   16(%rsp), %rax
        addq    %rax, %r8               /* next block of tmp rows */
        movq    48(%rsp), %rax
        imulq   24(%rsp), %rax
        addq    %rax, %r9               /* next block of A rows */
        jmp     .L1blk
.L1done:

        /* ==========================================================
         * phase 2 : D = beta * D + tmp * C
         * ========================================================== */
        movq    120(%rsp), %r8          /* first tmp row of block */
        movq    152(%rsp), %r9          /* first D   row of block */
        xorq    %r12, %r12
.L2blk:
        cmpq    40(%rsp), %r12
        jge     .L2done
        movq    40(%rsp), %rax
        subq    %r12, %rax
        cmpq    $8, %rax
        jle     1f
        movq    $8, %rax
1:      movq    %rax, 48(%rsp)
        addq    %rax, %r12

        /* scale the D rows of this block by beta */
        vmovddup 8(%rsp), %xmm4
        vinsertf128 $1, %xmm4, %ymm4, %ymm4
        movq    %r9, %r11
        movq    48(%rsp), %rax
        movq    %rax, 56(%rsp)
.L2s:
        VSET    %r11, %r11, %r15, %rax, %rcx, %ymm4, %xmm4, %ymm5, %xmm6
        addq    32(%rsp), %r11
        decq    56(%rsp)
        jnz     .L2s

        movq    %rbp, %rsi              /* cPtr = C + k*ls */
        xorq    %rdx, %rdx              /* k = 0 */
.L2k:
        cmpq    %r13, %rdx
        jge     .L2kend
        leaq    (%r8,%rdx,8), %rdi      /* &tmp[row][k] */
        movq    %r9, %r11               /* D row */
        movq    48(%rsp), %rax
        movq    %rax, 56(%rsp)
.L2r:
        vmovsd  (%rdi), %xmm3           /* tmp[row][k] */
        vmovddup %xmm3, %xmm4
        vinsertf128 $1, %xmm4, %ymm4, %ymm4
        VAXPY   %r11, %rsi, %r15, %rax, %rcx, %ymm4, %xmm4, %ymm5, %xmm6
        addq    32(%rsp), %r11
        addq    16(%rsp), %rdi
        decq    56(%rsp)
        jnz     .L2r
        addq    32(%rsp), %rsi          /* next C row */
        incq    %rdx
        jmp     .L2k
.L2kend:

        movq    48(%rsp), %rax
        imulq   16(%rsp), %rax
        addq    %rax, %r8               /* next block of tmp rows */
        movq    48(%rsp), %rax
        imulq   32(%rsp), %rax
        addq    %rax, %r9               /* next block of D rows */
        jmp     .L2blk
.L2done:

        vzeroupper
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
