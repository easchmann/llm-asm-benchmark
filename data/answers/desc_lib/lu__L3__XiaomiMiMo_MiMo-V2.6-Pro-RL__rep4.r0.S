/*
 * long lu(long n, double *A, long *ipiv);
 *
 * In-place LU factorisation with partial pivoting.
 *
 *   A is an n x n matrix stored row-major (element (i,j) at A[i*n+j]),
 *   ipiv has n 64-bit entries (output only).
 *
 * On exit the strict lower triangle of A holds L (unit diagonal not stored),
 * the diagonal and the upper triangle hold U, and ipiv[k] holds the row that
 * was swapped with row k in step k.  Returns 0 if no column had a zero pivot,
 * otherwise k+1 for the first such column k.
 *
 * Register map (main loop):
 *    r14 = n                     r15 = A
 *    r11 = ipiv                  rbx = 8*n  (row stride in bytes)
 *    r12 = k                     r13 = &A[k][0]
 *    rbp = &A[k][k]              rax = result
 *    xmm5 = pivot                xmm7 = |x| mask
 *    xmm0 = quotient (broadcast over both lanes)
 */

        .text
        .p2align 4
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              /* n                          */
        movq    %rsi, %r15              /* A                          */
        movq    %rdx, %r11              /* ipiv                       */
        leaq    (,%rdi,8), %rbx         /* row stride = 8*n bytes     */

        movabsq $0x7fffffffffffffff, %rcx
        movq    %rcx, %xmm7             /* absolute value mask        */

        xorl    %eax, %eax              /* result = 0                 */
        xorl    %r12d, %r12d            /* k = 0                      */
        movq    %r15, %r13              /* pointer to row k           */

.Lkloop:
        leaq    (%r13,%r12,8), %rbp     /* rbp = &A[k][k]             */

        /* -------- find pivot row p in column k, rows k..n-1 -------- */
        xorpd   %xmm1, %xmm1            /* maxabs = 0                 */
        movq    %r12, %rcx              /* p = k                      */
        movq    %r12, %r9               /* i = k                      */
        movq    %rbp, %rdi              /* scan pointer               */
.Lpivloop:
        movsd   (%rdi), %xmm2
        andpd   %xmm7, %xmm2            /* |A[i][k]|                  */
        ucomisd %xmm1, %xmm2
        jbe     .Lpivnext               /* not strictly larger        */
        movapd  %xmm2, %xmm1            /* maxabs = |A[i][k]|         */
        movq    %r9, %rcx               /* p = i                      */
.Lpivnext:
        addq    %rbx, %rdi              /* next row                   */
        incq    %r9
        cmpq    %r14, %r9
        jb      .Lpivloop

        movq    %rcx, (%r11)            /* ipiv[k] = p                */
        addq    $8, %r11

        /* -------- zero column? then divide/swaps do nothing -------- */
        xorpd   %xmm2, %xmm2
        ucomisd %xmm1, %xmm2
        je      .Lzerocol

        /* -------- swap rows k and p over their full length --------- */
        cmpq    %r12, %rcx
        je      .Lnoswap
        movq    %rcx, %r8
        imulq   %rbx, %r8
        addq    %r15, %r8               /* &A[p][0]                   */
        movq    %r13, %rdi              /* &A[k][0]                   */
        movq    %r14, %r10              /* n elements                 */
.Lswaploop:
        cmpq    $2, %r10
        jb      .Lswaptail
        movupd  (%rdi), %xmm0
        movupd  (%r8), %xmm3
        movupd  %xmm3, (%rdi)
        movupd  %xmm0, (%r8)
        addq    $16, %rdi
        addq    $16, %r8
        subq    $2, %r10
        jmp     .Lswaploop
.Lswaptail:
        testq   %r10, %r10
        je      .Lnoswap
        movsd   (%rdi), %xmm0
        movsd   (%r8), %xmm3
        movsd   %xmm3, (%rdi)
        movsd   %xmm0, (%r8)
.Lnoswap:

        /* -------- eliminate column k ------------------------------ */
        movsd   (%rbp), %xmm5           /* pivot = A[k][k]            */
        leaq    8(%rbp), %rsi           /* &A[k][k+1]                 */
        movq    %rbp, %rcx              /* column scan pointer        */
        movq    %r14, %r8
        subq    %r12, %r8
        decq    %r8                     /* rows below = n-k-1         */
        je      .Lnextcol
        movq    %r8, %r9                /* entries to update per row  */
.Lrowloop:
        addq    %rbx, %rcx              /* &A[i][k]                   */
        movsd   (%rcx), %xmm0
        divsd   %xmm5, %xmm0            /* quotient                   */
        movsd   %xmm0, (%rcx)           /* store it as L(i,k)         */
        unpcklpd %xmm0, %xmm0           /* broadcast to both lanes    */

        movq    %r9, %rdi               /* inner loop counter         */
        leaq    8(%rcx), %r10           /* dst = &A[i][k+1]           */
        movq    %rsi, %rdx              /* src = &A[k][k+1]           */
.Lupdloop:
        cmpq    $4, %rdi
        jb      .Lupd2
        movupd  (%rdx), %xmm1
        movupd  (%r10), %xmm2
        movupd  16(%rdx), %xmm3
        movupd  16(%r10), %xmm4
        mulpd   %xmm0, %xmm1
        mulpd   %xmm0, %xmm3
        subpd   %xmm1, %xmm2
        subpd   %xmm3, %xmm4
        movupd  %xmm2, (%r10)
        movupd  %xmm4, 16(%r10)
        addq    $32, %rdx
        addq    $32, %r10
        subq    $4, %rdi
        jmp     .Lupdloop
.Lupd2:
        cmpq    $2, %rdi
        jb      .Lupdtail
        movupd  (%rdx), %xmm1
        movupd  (%r10), %xmm2
        mulpd   %xmm0, %xmm1
        subpd   %xmm1, %xmm2
        movupd  %xmm2, (%r10)
        addq    $16, %rdx
        addq    $16, %r10
        subq    $2, %rdi
.Lupdtail:
        testq   %rdi, %rdi
        je      .Lrownext
        movsd   (%rdx), %xmm1
        movsd   (%r10), %xmm2
        mulsd   %xmm0, %xmm1
        subsd   %xmm1, %xmm2
        movsd   %xmm2, (%r10)
.Lrownext:
        decq    %r8
        jnz     .Lrowloop
        jmp     .Lnextcol

        /* -------- zero pivot column: note the first one ----------- */
.Lzerocol:
        testq   %rax, %rax
        jnz     .Lnextcol
        leaq    1(%r12), %rax           /* result = k+1               */
.Lnextcol:
        addq    %rbx, %r13              /* pointer to row k+1         */
        incq    %r12
        cmpq    %r14, %r12
        jb      .Lkloop

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
