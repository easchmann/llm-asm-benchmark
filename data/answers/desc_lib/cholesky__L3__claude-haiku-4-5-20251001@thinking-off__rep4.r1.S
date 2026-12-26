/* Cholesky decomposition: L*L^T = A
 * Input: n (rdi), A (rsi) - n x n symmetric matrix, row-major
 * Output: Lower triangular L stored in lower triangle of A
 * Return: 0 if success, k+1 if (k+1)x(k+1) block not positive definite
 */

.globl cholesky
.text

cholesky:
    /* rdi = n, rsi = A */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* r12 = n, r13 = A */
    mov %rdi, %r12
    mov %rsi, %r13
    
    xor %r14, %r14      /* k = 0 (diagonal index) */
    
.loop_k:
    cmp %r12, %r14
    jge .success
    
    /* Compute A[k,k] -= sum of L[k,j]^2 for j < k */
    /* Address of A[k,k] = A + k*n*8 + k*8 = A + (k*n + k)*8 */
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm0    /* A[k,k] */
    
    xor %r15, %r15      /* j = 0 */
    
.loop_j:
    cmp %r14, %r15
    jge .done_sum_k
    
    /* Get L[k,j] = A[k*n+j] */
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    mulsd %xmm1, %xmm1  /* xmm1 = L[k,j]^2 */
    subsd %xmm1, %xmm0
    
    inc %r15
    jmp .loop_j
    
.done_sum_k:
    /* Check if A[k,k] > 0 */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .not_pos_def
    
    /* Compute L[k,k] = sqrt(A[k,k]) */
    sqrtsd %xmm0, %xmm0
    
    /* Store L[k,k] back to A[k,k] */
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    /* Process rows i > k */
    mov %r14, %rbx
    inc %rbx             /* i = k+1 */
    
.loop_i:
    cmp %r12, %rbx
    jge .next_k
    
    /* Compute A[i,k] -= sum of L[i,j]*L[k,j] for j < k */
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm1    /* A[i,k] */
    
    xor %r15, %r15      /* j = 0 */
    
.loop_j2:
    cmp %r14, %r15
    jge .done_sum_ik
    
    /* Get L[i,j] = A[i*n+j] */
    mov %rbx, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    /* Get L[k,j] = A[k*n+j] */
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    mulsd %xmm3, %xmm2  /* L[i,j] * L[k,j] */
    subsd %xmm2, %xmm1
    
    inc %r15
    jmp .loop_j2
    
.done_sum_ik:
    /* L[i,k] = (A[i,k] - sum) / L[k,k] */
    divsd %xmm0, %xmm1  /* xmm1 = L[i,k], xmm0 still has L[k,k] */
    
    /* Store L[i,k] */
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm1, (%r13, %rax, 8)
    
    inc %rbx
    jmp .loop_i
    
.next_k:
    inc %r14
    jmp .loop_k
    
.success:
    xor %rax, %rax      /* return 0 */
    jmp .cleanup
    
.not_pos_def:
    mov %r14, %rax
    inc %rax             /* return k+1 */
    
.cleanup:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
