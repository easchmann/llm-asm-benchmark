/*
 * mm3:  G = (A * B) * (C * D)
 *
 * System V AMD64 ABI, GNU assembler (AT&T syntax), x86-64 Linux.
 *
 * Row-major double precision matrices:
 *      A : ni x nk     B : nk x nj     E : ni x nj   (scratch)
 *      C : nj x nm     D : nm x nl     F : nj x nl   (scratch)
 *      G : ni x nl     (output, initial contents are ignored)
 *
 * Strategy: three small GEMMs
 *      E = A*B,   F = C*D,   G = E*F
 *
 * Every output element is written exactly once with its complete dot
 * product, so the undefined initial contents of E and F are never read.
 *
 * Each GEMM is performed as
 *      for (block of at most 16 output rows)              <- keeps the
 *          for (row = ...)                                   right matrix
 *              for (col = 0; col + 8 <= n; col += 8)         hot in the
 *                  acc0 = acc1 = 0                           cache
 *                  for (r = 0; r < red; ++r) {
 *                      a   = broadcast(left[row][r]);
 *                      acc0 += a * right[r][col .. col+3];
 *                      acc1 += a * right[r][col+4 .. col+7];
 *                  }
 *                  store 8 doubles of out[row][col .. col+7]
 *              for (col = ...; col + 4 <= n; col += 4)     <- if any
 *                  (single ymm block, same dot product)
 *              for (col = [...;] col < n; ++col)           <- 0..3 columns
 *                  scalar double dot product
 *
 * All loads and stores are unaligned (vmovupd / vmovsd); `vzeroupper` is
 * issued before returning.  Only SSE2/AVX/AVX2 instructions are used, no
 * AVX-512, and no function is ever called.  All sizes are >= 1, which is
 * what the loop structure relies on when it counts rows down with `dec`.
 *
 * Argument / stack map (after the prologue pushes):
 *      ni = %rbx  nj = %rbp  nk = %r12  nl = %r13  nm = %r14  E = %r9
 *      [rsp+56] = A     [rsp+64] = B     [rsp+72] = F
 *      [rsp+80] = C     [rsp+88] = D     [rsp+96] = G
 *      ([rsp+0 .. +48] hold the saved r15,r14,r13,r12,rbp,rbx.)
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ---------------------------------------------------------------------------
 * GEMM macro:  out = left * right
 *
 *   outerN    register with the number of output rows        (read only)
 *   redN      register with the reduction length,
 *             i.e. the width of "left" and the height of "right" (read only)
 *   colN      register with the number of output columns,
 *             i.e. the width of "right" and of "out"          (read only)
 *   rightOff  stack offset (relative to %rsp) of the base pointer of "right"
 *
 * On entry  %rax  must point to the first row of "left",
 *           %r15  must point to the first row of "out".
 * On return %rax  points past the last used row of "left",
 *           %r15  points past the last written row of "out"  (both are
 *                 therefore ready to be used as the initial values of the
 *                 next call, although each phase re-initialises them).
 *
 * Clobbered: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r10, %r11, %r15,
 *            %ymm0-4 / %xmm0-2.
 * `outerN', `redN' and `colN' live in callee-saved registers and are never
 * written by the macro.
 * ---------------------------------------------------------------------------
 */
.macro GEMM outerN, redN, colN, rightOff

        movq    \outerN, %rdi           /* rows still to process */

1:      /* ---- block of at most 16 rows of the output / of left ---- */
        movq    $16, %rcx
        cmpq    %rdi, %rcx
        cmovaq  %rdi, %rcx              /* %rcx = min(16, rows left)  */
        subq    %rcx, %rdi              /* rows left after this block */

2:      /* ---- one output row ---- */
        movq    \rightOff(%rsp), %r8    /* %r8  = right, column 0      */
        movq    \colN, %r11
        andq    $-8, %r11               /* columns in complete 8-blocks */
        jz      5f

3:      /* ---- 8 output columns (two ymm accumulators) ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rax, %rdx              /* %rdx = walk over left row   */
        movq    %r8,  %rsi              /* %rsi = walk over right rows */
        movq    \redN, %r10             /* reduction counter           */
4:      vbroadcastsd (%rdx), %ymm1
        vmovupd (%rsi), %ymm2           /* right[r][col .. col+3]      */
        vmovupd 32(%rsi), %ymm4         /* right[r][col+4 .. col+7]    */
        vmulpd  %ymm2, %ymm1, %ymm2
        vmulpd  %ymm4, %ymm1, %ymm4
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $8, %rdx
        leaq    (%rsi,\colN,8), %rsi    /* next row of right           */
        decq    %r10
        jnz     4b
        vmovupd %ymm0, (%r15)
        vmovupd %ymm3, 32(%r15)
        addq    $64, %r15
        addq    $64, %r8
        subq    $8, %r11
        jnz     3b

5:      /* ---- one block of 4 columns, if any ---- */
        movq    \colN, %r10
        andq    $4, %r10
        jz      7f
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rax, %rdx
        movq    %r8,  %rsi
        movq    \redN, %r10
6:      vbroadcastsd (%rdx), %ymm1
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $8, %rdx
        leaq    (%rsi,\colN,8), %rsi
        decq    %r10
        jnz     6b
        vmovupd %ymm0, (%r15)
        addq    $32, %r15
        addq    $32, %r8

7:      /* ---- at most three leftover columns ---- */
        movq    \colN, %r11
        andq    $3, %r11
        jz      0f
8:      vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rax, %rdx
        movq    %r8,  %rsi
        movq    \redN, %r10
9:      vmovsd  (%rdx), %xmm1
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rdx
        leaq    (%rsi,\colN,8), %rsi
        decq    %r10
        jnz     9b
        vmovsd  %xmm0, (%r15)
        addq    $8, %r15
        addq    $8, %r8
        decq    %r11
        jnz     8b

0:      /* ---- next row / next block ---- */
        leaq    (%rax,\redN,8), %rax    /* first row of next left row  */
        decq    %rcx
        jnz     2b
        testq   %rdi, %rdi
        jnz     1b
.endm

mm3:
        pushq   %rbx                    /* 48 bytes of saved registers */
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* ni                        */
        movq    %rsi, %rbp              /* nj                        */
        movq    %rdx, %r12              /* nk                        */
        movq    %rcx, %r13              /* nl                        */
        movq    %r8,  %r14              /* nm                        */
        /* %r9 = E is kept untouched for the whole function            */

        /* ------------------------------------------------- E = A * B */
        movq    56(%rsp), %rax          /* A                         */
        movq    %r9, %r15               /* E                         */
        GEMM    %rbx, %r12, %rbp, 64    /* ni x nk times nk x nj -> nj */

        /* ------------------------------------------------- F = C * D */
        movq    80(%rsp), %rax          /* C                         */
        movq    72(%rsp), %r15          /* F                         */
        GEMM    %rbp, %r14, %r13, 88    /* nj x nm times nm x nl -> nl */

        /* ------------------------------------------------- G = E * F */
        movq    %r9, %rax               /* E                         */
        movq    96(%rsp), %r15          /* G                         */
        GEMM    %rbx, %rbp, %r13, 72    /* ni x nj times nj x nl -> nl */

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3
