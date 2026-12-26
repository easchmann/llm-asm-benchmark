/* call-id: 008542
 * long lu(long n, double *A, long *ipiv)
 * LU factorisation with partial pivoting, row-major, in place.
 *
 * rdi = n, rsi = A, rdx = ipiv
 */

        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              /* n            */
        movq    %rsi, %r15              /* A            */
        movq    %rdx, %r13              /* ipiv         */
        xorl    %ecx, %ecx              /* info = 0     */

        movq    %r14, %r9
        shlq    $3, %r9                 /* row stride in bytes = n*8 */
        xorl    %r8d, %r8d              /* k = 0        */

        movq    $0x7fffffffffffffff, %rax
        vmovq   %rax, %xmm15            /* absolute-value mask */

/* ---------------- loop over columns k ---------------- */
.Lkloop:
        cmpq    %r14, %r8
        jge     .Ldone

        movq    %r8, %rax
        imulq   %r9, %rax
        leaq    (%r15,%rax), %rbx       /* rbx = &A[k][0] */
        leaq    (%rbx,%r8,8), %r10      /* r10 = &A[k][k] */

/* ---- pivot search: rows k .. n-1 of column k ---- */
        movq    %r8, %rbp               /* p = k */
        vmovsd  (%r10), %xmm1
        vandpd  %xmm15, %xmm1, %xmm1    /* maxv = |A[k][k]| */
        movq    %r8, %rax               /* i = k */
        movq    %r10, %r11              /* ptr = &A[i][k] */
.Lpsearch:
        incq    %rax
        cmpq    %r14, %rax
        jge     .Lpdone
        addq    %r9, %r11
        vmovsd  (%r11), %xmm0
        vandpd  %xmm15, %xmm0, %xmm0
        vucomisd %xmm1, %xmm0
        jbe     .Lpsearch               /* keep first maximum */
        vmovapd %xmm0, %xmm1
        movq    %rax, %rbp
        jmp     .Lpsearch
.Lpdone:
        movq    %rbp, (%r13,%r8,8)      /* ipiv[k] = p */

        vxorpd  %xmm0, %xmm0, %xmm0
        vucomisd %xmm0, %xmm1
        jne     .Lnonzero
        jp      .Lnonzero
        /* whole column is zero: record info, do nothing else */
        testq   %rcx, %rcx
        jnz     .Lnextk
        leaq    1(%r8), %rcx
        jmp     .Lnextk

.Lnonzero:
/* ---- swap rows k and p over their full length ---- */
        cmpq    %r8, %rbp
        je      .Lnoswap
        movq    %rbp, %rax
        imulq   %r9, %rax
        leaq    (%r15,%rax), %r11       /* &A[p][0] */
        movq    %rbx, %r12              /* &A[k][0] */
        movq    %r14, %rax              /* count = n */
.Lswaploop:
        vmovsd  (%r12), %xmm0
        vmovsd  (%r11), %xmm2
        vmovsd  %xmm2, (%r12)
        vmovsd  %xmm0, (%r11)
        addq    $8, %r12
        addq    $8, %r11
        decq    %rax
        jnz     .Lswaploop
.Lnoswap:

/* ---- cnt = n-k-1 : number of rows below / cols to the right ---- */
        movq    %r14, %r12
        subq    %r8, %r12
        decq    %r12
        jle     .Lnextk

/* ---- divide column entries below the diagonal by the pivot ---- */
        vmovsd  (%r10), %xmm4           /* d = A[k][k] */
        leaq    (%r10,%r9), %r11        /* &A[k+1][k]  */
        movq    %r12, %rax
.Ldivloop:
        vmovsd  (%r11), %xmm0
        vdivsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    %r9, %r11
        decq    %rax
        jnz     .Ldivloop

/* ---- rank-1 update of the trailing submatrix ---- */
        leaq    8(%r10), %rdi           /* &A[k][k+1]   */
        leaq    (%r10,%r9), %rsi        /* &A[k+1][k]   */
        movq    %r12, %rbp              /* rows left    */
.Lrowloop:
        vbroadcastsd (%rsi), %ymm1      /* m = A[i][k]  */
        leaq    8(%rsi), %rdx           /* &A[i][k+1]   */
        movq    %rdi, %rax              /* &A[k][k+1]   */
        movq    %r12, %r11              /* j count      */

        cmpq    $4, %r11
        jb      .Ltail
.Lvecloop:
        vmovupd (%rax), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd (%rdx), %ymm3
        vsubpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx)
        addq    $32, %rax
        addq    $32, %rdx
        subq    $4, %r11
        cmpq    $4, %r11
        jae     .Lvecloop
.Ltail:
        testq   %r11, %r11
        jz      .Lrownext
.Ltailloop:
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%rdx), %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx)
        addq    $8, %rax
        addq    $8, %rdx
        decq    %r11
        jnz     .Ltailloop
.Lrownext:
        addq    %r9, %rsi
        decq    %rbp
        jnz     .Lrowloop

.Lnextk:
        incq    %r8
        jmp     .Lkloop

.Ldone:
        movq    %rcx, %rax
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lu, .-lu
        .section .note.GNU-stack,"",@progbits
