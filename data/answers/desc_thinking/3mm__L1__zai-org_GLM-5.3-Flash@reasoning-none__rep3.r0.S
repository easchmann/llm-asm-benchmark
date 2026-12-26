/*
 * mm3.S — x86-64 GNU assembler (AT&T syntax), System V ABI, Linux.
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Computes   E = A * B        (ni x nk) * (nk x nj)
 *            F = C * D        (nj x nm) * (nm x nl)
 *            G = E * F        (ni x nj) * (nj x nl)
 * using E and F as scratch space; G is only written, never read.
 *
 * Argument mapping (System V, 6 register + 6 stack arguments):
 *   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *   stack:  A B F C D G
 *
 * Uses only AVX (256-bit) instructions plus vzeroupper; no AVX-512 and
 * no function calls.  Each output element is accumulated in ascending k
 * order, so results match a naive scalar triple loop bit for bit.
 */

        .text
        .globl  mm3
        .type   mm3, @function

/*
 * MATMUL aptr, bptr, cptr, M, K, N
 *   c(i,j) = sum_k a(i,k)*b(k,j);  a: M x K, b: K x N, c: M x N, row major.
 *   c is completely overwritten.
 *   \M, \K, \N must be 64-bit registers holding the dimensions.
 *   Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm2, ymm0-ymm2.
 */
.macro  MATMUL  aptr, bptr, cptr, M, K, N
        movq    \aptr, %r8              /* current row of A        */
        movq    \bptr, %rdi             /* base of B               */
        movq    \cptr, %r9              /* current row of C        */
        movq    \M, %r10                /* rows remaining          */
.Lrow_\@:
        movq    \N, %rdx
        andq    $-4, %rdx               /* columns in full 4-wide chunks */
        xorl    %ecx, %ecx              /* j = 0                   */
.Lchunk_\@:
        cmpq    %rdx, %rcx
        jae     .Ltail_\@
        vxorpd  %ymm1, %ymm1, %ymm1     /* 4-wide accumulator = 0  */
        movq    %r8, %rax               /* &A[i][0]                */
        movq    %rdi, %rsi              /* &B[0][0]                */
        movq    \K, %r11
.Lk_\@:
        vbroadcastsd    (%rax), %ymm0   /* all lanes = A[i][k]     */
        addq    $8, %rax
        vmovupd (%rsi,%rcx,8), %ymm2    /* B[k][j] .. B[k][j+3]    */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        leaq    (%rsi,\N,8), %rsi       /* &B[k+1][0]              */
        decq    %r11
        jne     .Lk_\@
        vmovupd %ymm1, (%r9,%rcx,8)     /* C[i][j] .. C[i][j+3]    */
        addq    $4, %rcx
        jmp     .Lchunk_\@
.Ltail_\@:                              /* last (N mod 4) columns, scalar */
        cmpq    \N, %rcx
        jae     .Lnext_\@
        vxorpd  %xmm1, %xmm1, %xmm1
        movq    %r8, %rax
        movq    %rdi, %rsi
        movq    \K, %r11
.Lks_\@:
        vmovsd  (%rax), %xmm0           /* A[i][k]                 */
        addq    $8, %rax
        vmovsd  (%rsi,%rcx,8), %xmm2    /* B[k][j]                 */
        vmulsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm1
        leaq    (%rsi,\N,8), %rsi
        decq    %r11
        jne     .Lks_\@
        vmovsd  %xmm1, (%r9,%rcx,8)     /* C[i][j]                 */
        addq    $1, %rcx
        jmp     .Ltail_\@
.Lnext_\@:
        leaq    (%r8,\K,8), %r8         /* next row of A           */
        leaq    (%r9,\N,8), %r9         /* next row of C           */
        decq    %r10
        jne     .Lrow_\@
.endm

        .p2align 4
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        /* After the frame setup:
           rbp+16: A   rbp+24: B   rbp+32: F   rbp+40: C
           rbp+48: D   rbp+56: G                                     */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %r9                     /* E pointer for reuse in 3rd product */

        movq    %rdi, %rbx              /* ni */
        movq    %rsi, %r12              /* nj */
        movq    %rdx, %r13              /* nk */
        movq    %rcx, %r14              /* nl */
        movq    %r8,  %r15              /* nm */

        /* E = A * B :  (ni x nk) * (nk x nj)
           E pointer was in r9 at entry, saved at rbp-48.               */
        MATMUL  16(%rbp), 24(%rbp), -48(%rbp), %rbx, %r13, %r12

        /* F = C * D :  (nj x nm) * (nm x nl)                           */
        MATMUL  40(%rbp), 48(%rbp), 32(%rbp),  %r12, %r15, %r14

        /* G = E * F :  (ni x nj) * (nj x nl)                           */
        MATMUL  -48(%rbp), 32(%rbp), 56(%rbp), %rbx, %r12, %r14

        vzeroupper
        popq    %r9
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
