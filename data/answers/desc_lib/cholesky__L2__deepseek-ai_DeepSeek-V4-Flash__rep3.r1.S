/* cholesky.S - Cholesky decomposition */
.globl cholesky
.text

/* 
 * long cholesky(long n, double *A)
 * rdi = n, rsi = A
 * Returns 0 on success, or k+1 if leading (k+1)x(k+1) submatrix is not positive definite
 */

cholesky:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp          /* align stack */

    mov %rdi, %r15        /* n */
    mov %rsi, %r14        /* A */

    /* Check if n == 0 (shouldn't happen, but just in case) */
    test %r15, %r15
    jz .Lsuccess

    /* Outer loop: for k = 0 to n-1 */
    xor %r12, %r12        /* k = 0 */
.Louter_loop:
    cmp %r15, %r12
    jge .Ldone

    /* Compute A[k*n + k] = sqrt(A[k*n + k] - sum_{i=0}^{k-1} L[k*n+i]^2) */
    mov %r12, %rax
    imul %r15, %rax
    lea (%r14,%rax,8), %r13   /* r13 = &A[k][k] */

    movsd (%r13), %xmm0       /* xmm0 = A[k][k] */

    /* Subtract sum of squares from previous rows */
    test %r12, %r12
    jz .Lno_sq_sum
    xor %rbx, %rbx            /* i = 0 */
.Lsq_sum:
    mov %r12, %rax
    imul %r15, %rax
    add %rbx, %rax
    lea (%r14,%rax,8), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0        /* subtract L[k][i]^2 */
    inc %rbx
    cmp %r12, %rbx
    jl .Lsq_sum
.Lno_sq_sum:

    /* Check positive definite: require A[k][k] > 0 */
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .Lnot_positive        /* if A[k][k] <= 0, fail */

    /* Compute sqrt(A[k][k]) */
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r13)      /* store L[k][k] */

    /* Inner loop: for j = k+1 to n-1 */
    lea 1(%r12), %r13        /* j = k+1, use r13 as loop counter */
.Linner_loop:
    cmp %r15, %r13
    jge .Linner_done

    /* Compute A[j*n + k] = (A[j*n + k] - sum_{i=0}^{k-1} L[j*n+i]*L[k*n+i]) / L[k*n+k] */
    /* First compute the sum */
    mov %r13, %rax
    imul %r15, %rax
    add %r12, %rax
    lea (%r14,%rax,8), %r8    /* &A[j][k] */

    movsd (%r8), %xmm0        /* A[j][k] */

    test %r12, %r12
    jz .Lno_inner_sum
    xor %rcx, %rcx            /* i = 0 */
    pxor %xmm2, %xmm2        /* sum = 0 */
.Linner_sum:
    /* L[j*n + i] */
    mov %r13, %rax
    imul %r15, %rax
    add %rcx, %rax
    lea (%r14,%rax,8), %rax
    movsd (%rax), %xmm1       /* L[j][i] */

    /* L[k*n + i] */
    mov %r12, %rdx
    imul %r15, %rdx
    add %rcx, %rdx
    lea (%r14,%rdx,8), %rdx
    movsd (%rdx), %xmm3       /* L[k][i] */

    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm2        /* sum += L[j][i] * L[k][i] */
    inc %rcx
    cmp %r12, %rcx
    jl .Linner_sum

    subsd %xmm2, %xmm0        /* A[j][k] -= sum */
.Lno_inner_sum:

    /* Divide by L[k][k] */
    mov %r12, %rax
    imul %r15, %rax
    add %r12, %rax
    lea (%r14,%rax,8), %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r8)       /* store L[j][k] */

    inc %r13
    jmp .Linner_loop
.Linner_done:

    inc %r12
    jmp .Louter_loop

.Ldone:
    xor %eax, %eax           /* return 0 */
    jmp .Lepilogue

.Lnot_positive:
    /* Return k+1 */
    mov %r12, %rax
    inc %rax
    jmp .Lepilogue

.Lsuccess:
    xor %eax, %eax

.Lepilogue:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
