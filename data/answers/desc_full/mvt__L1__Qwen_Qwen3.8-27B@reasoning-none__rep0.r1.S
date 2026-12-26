    .text
    .globl mvt
    .type mvt, @function
    .p2align 4

/*
 * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 *
 * System V calling convention:
 *   rdi = n
 *   rsi = x1
 *   rdx = x2
 *   rcx = y_1
 *   r8  = y_2
 *   r9  = A
 *
 * Computes:
 *   x1[i] += sum_j A[i*n+j] * y_1[j]
 *   x2[i] += sum_j A[j*n+i] * y_2[j]
 */

mvt:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11

    /* Save arguments to callee-saved registers */
    mov    %rdi, %r11      /* n */
    mov    %rsi, %r12      /* x1 */
    mov    %rdx, %r13      /* x2 */
    mov    %rcx, %r14      /* y_1 */
    mov    %r8,  %r15      /* y_2 */
    mov    %r9,  %rbx      /* A */

    /* Check if n == 0 (though problem says n >= 1) */
    test   %r11, %r11
    jz     .Ldone

    /*
     * Part 1: for each row i, compute dot product with y_1 and add to x1[i]
     * x1[i] += sum_j A[i*n+j] * y_1[j]
     */

    xor    %r10, %r10      /* i = 0 */
.Lp1_outer:
    cmp    %r10, %r11
    jae    .Lp1_done

    /* Compute pointer to A[i*n] */
    mov    %r10, %rax
    imul   %r11, %rax       /* rax = i * n */
    lea    (%rbx, %rax, 8), %r8   /* r8 = &A[i*n], the start of row i */

    /* Initialize accumulator */
    xorps  %xmm0, %xmm0    /* acc = 0.0 */

    xor    %rax, %rax      /* j = 0 */
.Lp1_inner:
    cmp    %r11, %rax
    jae    .Lp1_inner_done

    /* Process 2 elements at a time */
    mov    %r11, %rcx
    sub    %rax, %rcx      /* rcx = remaining elements */
    cmp    $2, %rcx
    jb     .Lp1_inner_tail

    /* Load 2 doubles from row i of A at offset rax */
    movupd (%r8, %rax, 8), %xmm1

    /* Load 2 doubles from y_1 at offset rax */
    movupd (%r14, %rax, 8), %xmm2

    /* Multiply element-wise */
    mulpd  %xmm2, %xmm1

    /* Add to accumulator */
    addpd  %xmm1, %xmm0

    /* Advance by 2 */
    add    $2, %rax
    jmp    .Lp1_inner

.Lp1_inner_tail:
    /* Process remaining single element with scalar */
    mov    %r11, %rcx
    sub    %rax, %rcx
    test   %rcx, %rcx
    jz     .Lp1_inner_done

    /* Load A[i*n + rax] */
    movsd  (%r8, %rax, 8), %xmm1

    /* Load y_1[rax] */
    movsd  (%r14, %rax, 8), %xmm2

    /* Multiply */
    mulsd  %xmm2, %xmm1

    /* Add to the low double of accumulator */
    movlpd %xmm1, %xmm2     /* Put product in low half, zero high half */
    addpd  %xmm2, %xmm0

.Lp1_inner_done:
    /* Sum the two halves of xmm0 */
    movhlps %xmm0, %xmm1    /* xmm1.0 = xmm0.1 (high double) */
    unpcklpd %xmm1, %xmm1   /* xmm1 = [high, high] */
    unpcklpd %xmm0, %xmm0   /* xmm0 = [low, low] */
    addpd  %xmm1, %xmm0     /* xmm0 = [low+high, low+high] */
    /* Now xmm0.0 = total sum */

    /* Add to x1[i] */
    lea    (%r12, %r10, 8), %rax
    movsd  (%rax), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%rax)

    /* Next i */
    add    $1, %r10
    cmp    %r11, %r10
    jb     .Lp1_outer

.Lp1_done:
    /*
     * Part 2: for each column i, compute dot product with y_2 and add to x2[i]
     * x2[i] += sum_j A[j*n+i] * y_2[j]
     */

    xor    %r10, %r10      /* i = 0 */
.Lp2_outer:
    cmp    %r10, %r11
    jae    .Lp2_done

    /* Initialize accumulator */
    xorps  %xmm0, %xmm0    /* acc = 0.0 */

    xor    %rax, %rax      /* j = 0 */
.Lp2_inner:
    cmp    %r11, %rax
    jae    .Lp2_inner_done

    /* Process 2 elements at a time */
    mov    %r11, %rcx
    sub    %rax, %rcx      /* rcx = remaining elements */
    cmp    $2, %rcx
    jb     .Lp2_inner_tail

    /*
     * Load A[j*n + i] and A[(j+1)*n + i]
     * These are strided by n*8 bytes apart.
     */
    mov    %rax, %rcx
    imul   %r11, %rcx       /* rcx = j * n */
    lea    (%rbx, %rcx, 8), %rdx
    add    %r10, %rdx        /* rdx = A + (j*n + i) */

    /* Load A[j*n + i] */
    movsd  (%rdx), %xmm1

    /* Load y_2[j] */
    movsd  (%r15, %rax, 8), %xmm2

    /* Multiply */
    mulsd  %xmm2, %xmm1

    /* Add to accumulator */
    addsd  %xmm1, %xmm0

    /* Now process j+1 */
    add    $1, %rax

    /* Check if we still have at least 1 element */
    cmp    %r11, %rax
    jae    .Lp2_inner_done

    /* Load A[(j+1)*n + i] */
    mov    %rax, %rcx
    imul   %r11, %rcx       /* rcx = (j+1) * n */
    lea    (%rbx, %rcx, 8), %rdx
    add    %r10, %rdx        /* rdx = A + ((j+1)*n + i) */

    /* Load A[(j+1)*n + i] */
    movsd  (%rdx), %xmm1

    /* Load y_2[j+1] */
    movsd  (%r15, %rax, 8), %xmm2

    /* Multiply */
    mulsd  %xmm2, %xmm1

    /* Add to accumulator */
    addsd  %xmm1, %xmm0

    /* Advance by 2 */
    add    $1, %rax
    jmp    .Lp2_inner

.Lp2_inner_tail:
    /* Process remaining single element */
    mov    %r11, %rcx
    sub    %rax, %rcx
    test   %rcx, %rcx
    jz     .Lp2_inner_done

    /* Load A[j*n + i] */
    mov    %rax, %rcx
    imul   %r11, %rcx       /* rcx = j * n */
    add    %r10, %rcx        /* rcx = j*n + i */
    lea    (%rbx, %rcx, 8), %rdx

    movsd  (%rdx), %xmm1

    /* Load y_2[j] */
    movsd  (%r15, %rax, 8), %xmm2

    /* Multiply */
    mulsd  %xmm2, %xmm1

    /* Add to accumulator */
    addsd  %xmm1, %xmm0

.Lp2_inner_done:
    /* Add acc to x2[i] */
    lea    (%r13, %r10, 8), %rax
    movsd  (%rax), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%rax)

    /* Next i */
    add    $1, %r10
    cmp    %r11, %r10
    jb     .Lp2_outer

.Lp2_done:
.Ldone:
    /* Restore callee-saved registers */
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size mvt, .-mvt
