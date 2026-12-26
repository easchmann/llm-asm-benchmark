/*
 * mm3:  G = (A*B)(C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * System V AMD64 ABI.  All matrices are stored row-major.
 *
 * The work is done in three passes:
 *      E = A * B        (ni x nk) * (nk x nj)  ->  ni x nj
 *      F = C * D        (nj x nm) * (nm * nl)  ->  nj x nl
 *      G = E * F        (ni x nj) * (nj * nl)  ->  ni x nl
 *
 * E and F are used as scratch, G is written only.
 *
 * Each pass is a row-blocked triple loop:
 *      for a block of IB rows of the output,
 *          zero those rows,
 *          for k = 0 .. K-1
 *              broadcast X[i][k] and add a[k] * Y[k][:]
 *                  to every row of the block.
 * The inner loop walks contiguous memory and is vectorised with 256-bit
 * AVX (4 doubles) with a scalar epilogue.
 */

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function

/*
 * MATMUL(IB):   C := A * B
 *   A is N x K, B is K x M, C is N x M (row major).
 *
 * Entry values:
 *   %rbx = N   (rows still to be processed, counted down)
 *   %r13 = K
 *   %r12 = M
 *   %rdi = &A[i0][0]        (running, updated per block)
 *   %r11 = &B[0][0]         (base, constant)
 *   %rsi = &C[i0][0]        (running, updated per block)
 *
 * Scratch: %rax,%rcx,counters and pointer regs %rdx,%r8,%r9,%r10,%r14,%r15.
 */
        .macro  MATMUL  IB

        /* ---- outer loop: blocks of IB output rows ---- */
.Lblk\@:
        movq    $\IB, %r10              /* r10 = IB                 */
        cmpq    %r10, %rbx              /* remaining - IB           */
        cmovl   %rbx, %r10              /* nb = min(remaining, IB)  */
        subq    %r10, %rbx              /* remaining -= nb          */

        movq    %r10, %r9               /* nb * M (elements)        */
        imulq   %r12, %r9
        leaq    (%rsi,%r9,8), %r9       /* %r9 = end of this block  */

        /* ---- zero the whole output block (contiguous) ---- */
        movq    %rsi, %r15
        vpxor   %ymm1, %ymm1, %ymm1
.Lzv\@:
        leaq    32(%r15), %rax
        cmpq    %r9, %rax
        ja      .Lzs\@                  /* < 4 elements left        */
        vmovupd %ymm1, (%r15)
        movq    %rax, %r15
        jmp     .Lzv\@
.Lzs\@:
        cmpq    %r9, %r15
        jae     .Lzd\@
        movq    $0, (%r15)
        addq    $8, %r15
        jmp     .Lzs\@
.Lzd\@:

        /* ---- k loop over the inner dimension ---- */
        movq    %r11, %rdx              /* &B[0][0]                 */
        xorl    %r8d, %r8d              /* k = 0                    */
.Lk\@:
        cmpq    %r13, %r8
        jge     .Lkd\@
        leaq    (%rdi,%r8,8), %r14      /* &A[i0][k]                */
        movq    %rsi, %r15              /* &C[i0][0]                */

        /* ---- loop over the rows of the block ---- */
.Lrow\@:
        cmpq    %r9, %r15
        jae     .Lrd\@

        vbroadcastsd (%r14), %ymm0      /* a = A[i][k]              */

        /* ---- vector loop over M columns ---- */
        movq    %r12, %rcx              /* elements left in the row */
        xorq    %rax, %rax
        cmpq    $4, %rcx
        jl      .Lst\@
.Lvec\@:
        vmovupd (%rdx,%rax), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r15,%rax), %ymm1, %ymm1
        vmovupd %ymm1, (%r15,%rax)
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lvec\@

        /* ---- scalar tail (< 4 columns) ---- */
.Lst\@:
        testq   %rcx, %rcx
        jz      .Lnxt\@
.Lsc\@:
        movsd   (%rdx,%rax), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r15,%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%r15,%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lsc\@

.Lnxt\@:
        leaq    (%r15,%r12,8), %r15     /* next row of C            */
        leaq    (%r14,%r13,8), %r14     /* next element in A        */
        jmp     .Lrow\@

.Lrd\@:
        leaq    (%rdx,%r12,8), %rdx     /* next row of B            */
        incq    %r8
        jmp     .Lk\@

        /* ---- advance to the next block ---- */
.Lkd\@:
        imulq   %r13, %r10              /* nb * K                   */
        leaq    (%rdi,%r10,8), %rdi     /* &A[i0+nb][0]             */
        movq    %r9, %rsi               /* &C[i0+nb][0]             */
        testq   %rbx, %rbx
        jnz     .Lblk\@
        .endm


mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        /* keep sizes / pointers in local stack slots */
        movq    %rdi, -48(%rbp)         /* ni                       */
        movq    %rsi, -56(%rbp)         /* nj                       */
        movq    %rdx, -64(%rbp)         /* nk                       */
        movq    %rcx, -72(%rbp)         /* nl                       */
        movq    %r8,  -80(%rbp)         /* nm                       */
        movq    %r9,  -88(%rbp)         /* E                        */
        movq    56(%rbp), %rax
        movq    %rax, -96(%rbp)         /* G                        */

        /* ================== E = A * B ================== */
        movq    -48(%rbp), %rbx         /* N = ni                   */
        movq    -64(%rbp), %r13         /* K = nk                   */
        movq    -56(%rbp), %r12         /* M = nj                   */
        movq    16(%rbp),  %rdi         /* A                        */
        movq    24(%rbp),  %r11         /* B                        */
        movq    -88(%rbp), %rsi         /* E                        */
        MATMUL  8

        /* ================== F = C * D ================== */
        movq    -56(%rbp), %rbx         /* N = nj                   */
        movq    -80(%rbp), %r13         /* K = nm                   */
        movq    -72(%rbp), %r12         /* M = nl                   */
        movq    40(%rbp),  %rdi         /* C                        */
        movq    48(%rbp),  %r11         /* D                        */
        movq    32(%rbp),  %rsi         /* F                        */
        MATMUL  8

        /* ================== G = E * F ================== */
        movq    -48(%rbp), %rbx         /* N = ni                   */
        movq    -56(%rbp), %r13         /* K = nj                   */
        movq    -72(%rbp), %r12         /* M = nl                   */
        movq    -88(%rbp), %rdi         /* E                        */
        movq    32(%rbp),  %r11         /* F                        */
        movq    -96(%rbp), %rsi         /* G                        */
        MATMUL  8

        vzeroupper

        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
