.globl trmm

.text

/* 
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Compute B = alpha * A^T * B.
 * A is m x m unit lower triangular, stored row-major.
 * B is m x n, stored row-major, overwritten with the result.
 */

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    vbroadcastsd %xmm0, %ymm0   /* ymm0 = alpha repeated 4 times */

    /* byte strides */
    leaq    (,%r13,8), %r9      /* 8*n */
    leaq    (,%r12,8), %r10     /* 8*m */

    /* vector loop upper bound: n - 4 */
    movq    %r13, %rbp
    subq    $4, %rbp

    xorl    %ebx, %ebx          /* i = 0 */
.L_outer:
    cmpq    %r12, %rbx
    jge     .L_done

    /* r11 = &B[i][0] */
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r11

    xorl    %r8d, %r8d          /* j = 0 */
    cmpq    $0, %rbp
    jl      .L_scalar_loop

.L_vector_loop:
    cmpq    %rbp, %r8
    jg      .L_scalar_loop

    /* rdx = &B[i][j] */
    leaq    (%r11,%r8,8), %rdx
    vmovupd (%rdx), %ymm1       /* accumulator = B[i][j..j+3] */

    /* rsi = &A[i+1][i] */
    leaq    1(%rbx), %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r14,%rax,8), %rsi

    /* rdi = &B[i+1][j] */
    leaq    1(%rbx), %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    leaq    (%r15,%rax,8), %rdi

    /* number of lower rows to process: m - i - 1 */
    movq    %r12, %rcx
    subq    %rbx, %rcx
    subq    $1, %rcx
    testq   %rcx, %rcx
    jle     .L_vector_scale

.L_vector_inner:
    vmovsd  (%rsi), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmovupd (%rdi), %ymm2

    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    %r10, %rsi          /* next row of A */
    addq    %r9, %rdi           /* next row of B */
    decq    %rcx
    jnz     .L_vector_inner

.L_vector_scale:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $4, %r8
    jmp     .L_vector_loop

.L_scalar_loop:
    cmpq    %r13, %r8
    jge     .L_next_i

    leaq    (%r11,%r8,8), %rdx
    vmovsd  (%rdx), %xmm1       /* scalar accumulator */

    leaq    1(%rbx), %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r14,%rax,8), %rsi

    leaq    1(%rbx), %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    leaq    (%r15,%rax,8), %rdi

    movq    %r12, %rcx
    subq    %rbx, %rcx
    subq    $1, %rcx
    testq   %rcx, %rcx
    jle     .L_scalar_scale

.L_scalar_inner:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    %r10, %rsi
    addq    %r9, %rdi
    decq    %rcx
    jnz     .L_scalar_inner

.L_scalar_scale:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    incq    %r8
    jmp     .L_scalar_loop

.L_next_i:
    incq    %rbx
    jmp     .L_outer

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
