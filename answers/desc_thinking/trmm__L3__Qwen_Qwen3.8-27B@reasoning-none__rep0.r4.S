    .text
    .globl trmm
    .type trmm, @function

trmm:
    /* System V calling convention:
     * %rdi = m
     * %rsi = n
     * %rdx = alpha (double in xmm0)
     * %rcx = A (const double*)
     * %r8  = B (double*)
     */
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12        /* r12 = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rcx, %r14        /* r14 = A */
    movq    %r8,  %r15        /* r15 = B */

    /* m == 1 special case: B[i][j] = alpha * B[i][j] */
    cmpq    $1, %r12
    je      .Lm1

    /* Save m for later use */
    movq    %r12, %rbx        /* rbx = m */

    /* Outer loop: i from m-1 down to 0 */
    decq    %r12              /* r12 = i = m-1 */

.Louter:
    /* r12 = i, rbx = m, r13 = n, r14 = A, r15 = B, xmm0 = alpha */

    /* Column loop: j = 0 to n-1 */
    movq    $0, %r9           /* r9 = j */

.Lcol:
    /* Process B[i][j] */
    /* &B[i][j] = B + (i*n + j)*8 */
    movq    %r13, %rax
    imulq   %r12, %rax        /* rax = i * n */
    leaq    (%r15, %rax, 8), %r10
    leaq    (%r10, %r9, 8), %rax
    movsd   (%rax), %xmm1     /* xmm1 = B[i][j] */

    /* k-loop: k from i+1 to m-1 */
    addq    $1, %r12, %r11    /* r11 = i+1 = k_start */

.Lk_loop:
    /* if r11 >= rbx (m), exit */
    cmpq    %rbx, %r11
    jge     .Lend_k

    /* A[k][i] = A[k*m + i] = A + (r11*rbx + r12)*8 */
    movq    %rbx, %rax
    imulq   %r11, %rax        /* rax = k * m */
    addq    %r12, %rax        /* rax = k*m + i */
    leaq    (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm2     /* xmm2 = A[k][i] */

    /* B[k][j] = B + (k*n + j)*8 */
    movq    %r13, %r10
    imulq   %r11, %r10        /* r10 = k * n */
    addq    %r9, %r10         /* r10 = k*n + j */
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm3     /* xmm3 = B[k][j] */

    /* xmm1 += xmm2 * xmm3 */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %r11              /* k++ */
    jmp     .Lk_loop

.Lend_k:
    /* B[i][j] = alpha * xmm1 */
    mulsd   %xmm0, %xmm1
    movq    %r13, %rax
    imulq   %r12, %rax        /* rax = i * n */
    leaq    (%r15, %rax, 8), %r10
    leaq    (%r10, %r9, 8), %rax
    movsd   %xmm1, (%rax)

    /* j++ */
    incq    %r9
    cmpq    %r13, %r9
    jl      .Lcol

    /* i-- */
    decq    %r12
    jge     .Louter

    jmp     .Ldone

.Lm1:
    /* m == 1: B = alpha * B, n elements */
    leaq    (%r15, %r13, 8), %r10
.Lm1loop:
    movsd   (%r15), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15)
    addq    $8, %r15
    cmpq    %r10, %r15
    jb      .Lm1loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size trmm, .-trmm
