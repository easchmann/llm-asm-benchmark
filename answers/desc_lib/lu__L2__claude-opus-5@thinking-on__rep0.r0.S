/* call-id: 422094 */
/* LU factorisation with partial pivoting (row-major, 0-based ipiv)
 *
 *   long lu(long n, double *A, long *ipiv)
 *
 * rdi = n, rsi = A, rdx = ipiv
 */

        .text
        .globl  lu
        .type   lu, @function

lu:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        xorl    %eax, %eax
        testq   %rdi, %rdi
        jle     .Lepilogue_eax          /* n <= 0 : nothing to do, return 0 */

        movq    %rdi, %r8
        shlq    $3, %r8                 /* r8 = row stride in bytes = 8*n */
        xorl    %r10d, %r10d            /* r10 = return value (0 = all ok) */
        xorl    %r9d, %r9d              /* r9  = k = 0                     */

        /* xmm15 = absolute-value mask (low 64 bits used) */
        movq    $0x7fffffffffffffff, %rax
        vmovq   %rax, %xmm15

/* ---------------------------------------------------------------- */
.Lkloop:
        /* r11 = &A[k][0] ; rbx = &A[k][k] */
        movq    %r9, %rax
        imulq   %r8, %rax
        leaq    (%rsi,%rax), %r11
        leaq    (%r11,%r9,8), %rbx

        /* ---- pivot search: p = argmax_{i>=k} |A[i][k]| (smallest index) */
        movq    %r9, %r12               /* p = k            */
        vmovsd  (%rbx), %xmm0
        vandpd  %xmm15, %xmm0, %xmm0    /* maxv = |A[k][k]| */
        movq    %r9, %r13               /* i = k            */
        movq    %rbx, %r14              /* ptr = &A[k][k]   */
.Lps:
        incq    %r13
        addq    %r8, %r14
        cmpq    %rdi, %r13
        jge     .Lpsdone
        vmovsd  (%r14), %xmm1
        vandpd  %xmm15, %xmm1, %xmm1
        vcomisd %xmm0, %xmm1            /* |A[i][k]| vs maxv */
        jbe     .Lps
        vmovapd %xmm1, %xmm0
        movq    %r13, %r12
        jmp     .Lps
.Lpsdone:
        movq    %r12, (%rdx,%r9,8)      /* ipiv[k] = p */

        /* ---- zero pivot ? */
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        jne     .Lnonzero
        testq   %r10, %r10
        jnz     .Lnextk
        leaq    1(%r9), %r10            /* first singular column: ret = k+1 */
        jmp     .Lnextk

/* ---------------------------------------------------------------- */
.Lnonzero:
        /* ---- row interchange k <-> p (full rows, all n columns) */
        cmpq    %r9, %r12
        je      .Lnoswap
        movq    %r12, %rax
        imulq   %r8, %rax
        leaq    (%rsi,%rax), %r14       /* &A[p][0] */
        movq    %r11, %rcx              /* &A[k][0] */
        movq    %rdi, %rax              /* n elements */

        /* vector part: 4 doubles at a time */
.Lswp4:
        cmpq    $4, %rax
        jl      .Lswp1c
        vmovupd (%rcx), %ymm0
        vmovupd (%r14), %ymm1
        vmovupd %ymm1, (%rcx)
        vmovupd %ymm0, (%r14)
        addq    $32, %rcx
        addq    $32, %r14
        subq    $4, %rax
        jmp     .Lswp4
.Lswp1c:
        testq   %rax, %rax
        jz      .Lnoswap
.Lswp1:
        vmovsd  (%rcx), %xmm0
        vmovsd  (%r14), %xmm1
        vmovsd  %xmm1, (%rcx)
        vmovsd  %xmm0, (%r14)
        addq    $8, %rcx
        addq    $8, %r14
        decq    %rax
        jnz     .Lswp1

.Lnoswap:
        vmovsd  (%rbx), %xmm2           /* pivot value A[k][k] */

        movq    %rdi, %r15
        subq    %r9, %r15
        decq    %r15                    /* m = n - k - 1 */
        testq   %r15, %r15
        jle     .Lnextk

        leaq    (%rbx,%r8), %r14        /* &A[k+1][k] */
        movq    %r15, %r13              /* row counter */

/* ---- elimination: for i = k+1..n-1 */
.Lirow:
        vmovsd  (%r14), %xmm1
        vdivsd  %xmm2, %xmm1, %xmm1     /* l = A[i][k] / pivot */
        vmovsd  %xmm1, (%r14)
        vbroadcastsd %xmm1, %ymm3

        leaq    8(%rbx), %rcx           /* src = &A[k][k+1] */
        leaq    8(%r14), %r12           /* dst = &A[i][k+1] */
        movq    %r15, %rax              /* m columns */

.Lj4:
        cmpq    $4, %rax
        jl      .Lj1c
        vmovupd (%rcx), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd (%r12), %ymm5
        vsubpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r12)
        addq    $32, %rcx
        addq    $32, %r12
        subq    $4, %rax
        jmp     .Lj4
.Lj1c:
        testq   %rax, %rax
        jz      .Linext
.Lj1:
        vmovsd  (%rcx), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  (%r12), %xmm5
        vsubsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r12)
        addq    $8, %rcx
        addq    $8, %r12
        decq    %rax
        jnz     .Lj1

.Linext:
        addq    %r8, %r14
        decq    %r13
        jnz     .Lirow

/* ---------------------------------------------------------------- */
.Lnextk:
        incq    %r9
        cmpq    %rdi, %r9
        jl      .Lkloop

        movq    %r10, %rax

.Lepilogue_eax:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   lu, .-lu
        .section .note.GNU-stack,"",@progbits
