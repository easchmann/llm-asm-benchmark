.global cholesky

.text
.align 16

/*
 * Cholesky decomposition: A = L * L^T
 * Input: rdi = n (matrix size)
 *        rsi = A (pointer to n x n matrix in row-major order)
 * Output: rax = 0 if successful, k+1 if the (k+1)x(k+1) block is not positive definite
 *
 * Algorithm:
 * For k = 0 to n-1:
 *   A[k,k] = sqrt(A[k,k] - sum of A[k,j]^2 for j < k)
 *   if A[k,k] <= 0: return k+1
 *   For i = k+1 to n-1:
 *     A[i,k] = (A[i,k] - sum of A[i,j]*A[k,j] for j < k) / A[k,k]
 */

cholesky:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp

    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %r13          /* r13 = A */
    xor %r14, %r14          /* r14 = k (loop counter) */

.L_k_loop:
    cmp %r14, %r12
    jle .L_done

    /* Compute index for A[k,k] */
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax          /* rax = k*n + k */
    lea (%r13, %rax, 8), %r15  /* r15 = &A[k,k] */

    /* Compute sum of A[k,j]^2 for j < k */
    xorpd %xmm0, %xmm0      /* xmm0 = 0.0 (sum) */
    xor %rbx, %rbx          /* rbx = j */

.L_diag_sum_loop:
    cmp %r14, %rbx
    jge .L_diag_sum_done

    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm1  /* xmm1 = A[k,j] */
    mulsd %xmm1, %xmm1            /* xmm1 = A[k,j]^2 */
    addsd %xmm1, %xmm0            /* xmm0 += A[k,j]^2 */

    inc %rbx
    jmp .L_diag_sum_loop

.L_diag_sum_done:
    /* A[k,k] = sqrt(A[k,k] - sum) */
    movsd (%r15), %xmm1     /* xmm1 = A[k,k] */
    subsd %xmm0, %xmm1      /* xmm1 = A[k,k] - sum */

    /* Check if positive definite */
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe .L_not_positive_definite

    sqrtsd %xmm1, %xmm1     /* xmm1 = sqrt(A[k,k] - sum) */
    movsd %xmm1, (%r15)     /* A[k,k] = sqrt(...) */

    /* Now process rows i = k+1 to n-1 */
    mov %r14, %r8
    inc %r8                 /* r8 = k+1 */

.L_i_loop:
    cmp %r8, %r12
    jle .L_k_loop_next

    /* Compute index for A[i,k] */
    mov %r8, %rax
    imul %r12, %rax
    add %r14, %rax          /* rax = i*n + k */
    lea (%r13, %rax, 8), %r9   /* r9 = &A[i,k] */

    /* Compute sum of A[i,j]*A[k,j] for j < k */
    xorpd %xmm0, %xmm0      /* xmm0 = 0.0 (sum) */
    xor %rbx, %rbx          /* rbx = j */

.L_off_diag_sum_loop:
    cmp %r14, %rbx
    jge .L_off_diag_sum_done

    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm1  /* xmm1 = A[i,j] */

    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm2  /* xmm2 = A[k,j] */

    mulsd %xmm2, %xmm1            /* xmm1 = A[i,j] * A[k,j] */
    addsd %xmm1, %xmm0            /* xmm0 += A[i,j] * A[k,j] */

    inc %rbx
    jmp .L_off_diag_sum_loop

.L_off_diag_sum_done:
    /* A[i,k] = (A[i,k] - sum) / A[k,k] */
    movsd (%r9), %xmm1      /* xmm1 = A[i,k] */
    subsd %xmm0, %xmm1      /* xmm1 = A[i,k] - sum */
    movsd (%r15), %xmm2     /* xmm2 = A[k,k] */
    divsd %xmm2, %xmm1      /* xmm1 = (A[i,k] - sum) / A[k,k] */
    movsd %xmm1, (%r9)      /* A[i,k] = ... */

    inc %r8
    jmp .L_i_loop

.L_k_loop_next:
    inc %r14
    jmp .L_k_loop

.L_done:
    xor %rax, %rax          /* return 0 */
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.L_not_positive_definite:
    mov %r14, %rax
    inc %rax                /* return k+1 */
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
