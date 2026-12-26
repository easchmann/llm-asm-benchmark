/* cholesky.S - x86-64 Cholesky decomposition implementation */

.globl cholesky
.text

/*
 * long cholesky(long n, double *A)
 * rdi = n
 * rsi = A (pointer to matrix)
 * returns rax = 0 on success, k+1 if not positive definite at step k
 */
cholesky:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp

    /* rdi = n, rsi = A */
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = A */
    xor %r14, %r14           /* r14 = k (current column/row) */
    xor %rax, %rax           /* rax = return value (0 initially) */

    /* Check if n < 1 */
    cmp $1, %r12
    jl .cholesky_done

.cholesky_loop_k:
    cmp %r14, %r12
    jle .cholesky_done

    /* Compute A[k*n + k] = A[k*n + k] - sum of squares */
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax           /* rax = k*n + k (linear index) */
    shl $3, %rax             /* rax = byte offset */

    xorpd %xmm0, %xmm0       /* xmm0 = 0.0 (sum) */

    /* Inner loop: j from 0 to k-1 */
    xor %r15, %r15           /* r15 = j */

.cholesky_sum_j:
    cmp %r14, %r15
    jge .cholesky_diag_compute

    mov %r14, %rbx
    imul %r12, %rbx
    add %r15, %rbx           /* rbx = k*n + j */
    shl $3, %rbx
    movsd (%r13, %rbx), %xmm1  /* xmm1 = A[k*n + j] = L[k][j] */
    mulsd %xmm1, %xmm1       /* xmm1 = L[k][j]^2 */
    addsd %xmm1, %xmm0       /* xmm0 += L[k][j]^2 */

    inc %r15
    jmp .cholesky_sum_j

.cholesky_diag_compute:
    mov %r14, %rbx
    imul %r12, %rbx
    add %r14, %rbx
    shl $3, %rbx
    movsd (%r13, %rbx), %xmm1  /* xmm1 = A[k*n + k] */
    subsd %xmm0, %xmm1         /* xmm1 = A[k*n + k] - sum */
    
    /* Check if xmm1 <= 0 (not positive definite) */
    xorpd %xmm2, %xmm2
    ucomisd %xmm1, %xmm2
    jae .cholesky_not_positive_definite

    /* Take square root: L[k][k] = sqrt(A[k][k] - sum) */
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, (%r13, %rbx)

    /* Now compute L[i][k] for i > k */
    mov %r14, %r15
    inc %r15                 /* r15 = k+1 */

.cholesky_loop_i:
    cmp %r12, %r15
    jge .cholesky_next_k

    /* Compute A[i*n + k] = (A[i*n + k] - sum of L[i][j]*L[k][j]) / L[k][k] */
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax           /* rax = i*n + k */
    shl $3, %rax
    
    xorpd %xmm0, %xmm0       /* xmm0 = 0.0 (sum) */
    
    xor %rbx, %rbx           /* rbx = j */

.cholesky_sum_i_j:
    cmp %r14, %rbx
    jge .cholesky_i_k_compute

    mov %r15, %rcx
    imul %r12, %rcx
    add %rbx, %rcx           /* rcx = i*n + j */
    shl $3, %rcx
    movsd (%r13, %rcx), %xmm1  /* xmm1 = L[i][j] */

    mov %r14, %rcx
    imul %r12, %rcx
    add %rbx, %rcx           /* rcx = k*n + j */
    shl $3, %rcx
    movsd (%r13, %rcx), %xmm2  /* xmm2 = L[k][j] */

    mulsd %xmm2, %xmm1       /* xmm1 = L[i][j] * L[k][j] */
    addsd %xmm1, %xmm0       /* xmm0 += L[i][j] * L[k][j] */

    inc %rbx
    jmp .cholesky_sum_i_j

.cholesky_i_k_compute:
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax           /* rax = i*n + k */
    shl $3, %rax
    
    movsd (%r13, %rax), %xmm1  /* xmm1 = A[i*n + k] */
    subsd %xmm0, %xmm1         /* xmm1 = A[i*n + k] - sum */

    mov %r14, %rbx
    imul %r12, %rbx
    add %r14, %rbx
    shl $3, %rbx
    movsd (%r13, %rbx), %xmm2  /* xmm2 = L[k][k] */

    divsd %xmm2, %xmm1         /* xmm1 = (A[i*n + k] - sum) / L[k][k] */
    movsd %xmm1, (%r13, %rax)  /* A[i*n + k] = L[i][k] */

    inc %r15
    jmp .cholesky_loop_i

.cholesky_next_k:
    inc %r14
    jmp .cholesky_loop_k

.cholesky_not_positive_definite:
    mov %r14, %rax
    inc %rax                 /* return k+1 */
    jmp .cholesky_cleanup

.cholesky_done:
    xor %rax, %rax           /* return 0 */

.cholesky_cleanup:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
