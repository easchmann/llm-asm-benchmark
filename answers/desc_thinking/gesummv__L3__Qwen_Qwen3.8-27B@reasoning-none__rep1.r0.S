    .globl gesummv
    .text
    .p2align 4
gesummv:
    /*
     * void gesummv(long n, double alpha, double beta,
     *              const double *A, const double *B,
     *              double *tmp, const double *x, double *y)
     *
     * y[i] = alpha * dot(A[i,:], x) + beta * dot(B[i,:], x)
     *
     * SysV AMD64:
     *   %rdi = n
     *   %xmm0 = alpha
     *   %xmm1 = beta
     *   %rsi = A
     *   %rdx = B
     *   %rcx = tmp
     *   %r8  = x
     *   %r9  = y
     */

    /* Save callee-saved regs: rbx, r12, r13, r14, r15 */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate space for alpha, beta (16 bytes), keep stack 16-byte aligned */
    subq    $16, %rsp

    movq    %rdi, %rbx        /* rbx = n */
    movq    %rsi, %r12        /* r12 = A */
    movq    %rdx, %r13        /* r13 = B */
    movq    %r8,  %r14        /* r14 = x */
    movq    %r9,  %r15        /* r15 = y */

    movsd   %xmm0, (%rsp)     /* save alpha */
    movsd   %xmm1, 8(%rsp)    /* save beta */

    /* Outer loop: i = 0 .. n-1 */
    xorl    %ecx, %ecx        /* i = 0 */

L_outer:
    /* Compute row offset: i * n */
    movq    %rcx, %r10
    imulq   %rbx, %r10        /* r10 = i * n */

    /* Pointers to A[i,:] and B[i,:] */
    leaq    (%r12, %r10, 8), %rax    /* rax = &A[i*n] */
    leaq    (%r13, %r10, 8), %r8     /* r8  = &B[i*n] */

    /* Inner loop over j */
    xorl    %edx, %edx        /* j = 0, rdx = j */

    xorpd   %xmm0, %xmm0      /* dot_A = 0 */
    xorpd   %xmm1, %xmm1      /* dot_B = 0 */

    movq    %r14, %rsi        /* rsi = x */

L_inner:
    /* Load A[i*n + j] */
    movsd   (%rax), %xmm2
    /* Load x[j] */
    movsd   (%rsi), %xmm3
    /* dot_A += A[i,j] * x[j] */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    /* Load B[i*n + j] */
    movsd   (%r8), %xmm2
    /* x[j] is still in xmm3 */
    /* dot_B += B[i,j] * x[j] */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    /* Advance pointers */
    addq    $8, %rax
    addq    $8, %r8
    addq    $8, %rsi
    incq    %rdx

    /* Loop while j < n */
    cmpq    %rbx, %rdx
    jne     L_inner

    /* Load alpha and beta */
    movsd   (%rsp), %xmm2     /* alpha */
    mulsd   %xmm0, %xmm2       /* alpha * dot_A */

    movsd   8(%rsp), %xmm3     /* beta */
    mulsd   %xmm1, %xmm3       /* beta * dot_B */

    addsd   %xmm3, %xmm2       /* alpha*dot_A + beta*dot_B */

    /* Store into y[i] */
    leaq    (%r15, %r10, 8), %rdx   /* rdx = &y[i] */
    movsd   %xmm2, (%rdx)

    /* Next row */
    incq    %rcx
    cmpq    %rbx, %rcx
    jne     L_outer

    /* Epilogue */
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
