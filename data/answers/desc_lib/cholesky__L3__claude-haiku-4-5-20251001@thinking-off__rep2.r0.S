/* x86-64 Assembly implementation of Cholesky factorization */
/* long cholesky(long n, double *A) */

.globl cholesky

cholesky:
    /* Arguments:
       rdi = n (matrix dimension)
       rsi = A (pointer to matrix data)
    */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* r12 = n, r13 = A */
    mov %rdi, %r12
    mov %rsi, %r13
    
    /* rax = return value (0 for success) */
    xor %rax, %rax
    
    /* If n <= 0, return 0 */
    cmp $0, %r12
    jle .Lreturn
    
    /* r14 = k (current column/row index) */
    xor %r14, %r14
    
.Louter_loop:
    cmp %r14, %r12
    jle .Lreturn
    
    /* Compute A[k,k] -= sum of A[k,j]^2 for j < k */
    /* Calculate offset of A[k,k] */
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13, %rax, 8), %r15  /* r15 = &A[k,k] */
    
    movsd (%r15), %xmm0        /* xmm0 = A[k,k] */
    
    /* Sum A[k,j]^2 for j < k */
    xor %rbx, %rbx             /* rbx = j */
    xorpd %xmm1, %xmm1        /* xmm1 = sum */
    
.Lsum_loop:
    cmp %rbx, %r14
    jle .Lsum_done
    
    /* Calculate offset of A[k,j] */
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm2   /* xmm2 = A[k,j] */
    
    mulsd %xmm2, %xmm2             /* xmm2 = A[k,j]^2 */
    addsd %xmm2, %xmm1             /* xmm1 += A[k,j]^2 */
    
    inc %rbx
    jmp .Lsum_loop
    
.Lsum_done:
    subsd %xmm1, %xmm0         /* xmm0 = A[k,k] - sum */
    
    /* Check if A[k,k] > 0 */
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .Lnot_positive         /* if A[k,k] <= 0, not positive definite */
    
    /* A[k,k] = sqrt(A[k,k]) */
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r15)        /* Store back A[k,k] */
    
    /* For i > k, compute A[i,k] */
    mov %r14, %rbx
    inc %rbx                   /* rbx = i = k+1 */
    
.Linner_loop:
    cmp %rbx, %r12
    jle .Louter_loop_next
    
    /* Calculate offset of A[i,k] */
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13, %rax, 8), %r15  /* r15 = &A[i,k] */
    
    movsd (%r15), %xmm0        /* xmm0 = A[i,k] */
    
    /* Sum A[i,j] * A[k,j] for j < k */
    xor %r8, %r8               /* r8 = j */
    xorpd %xmm1, %xmm1        /* xmm1 = sum */
    
.Linner_sum_loop:
    cmp %r8, %r14
    jle .Linner_sum_done
    
    /* Calculate offset of A[i,j] */
    mov %rbx, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13, %rax, 8), %xmm2   /* xmm2 = A[i,j] */
    
    /* Calculate offset of A[k,j] */
    mov %r14, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13, %rax, 8), %xmm3   /* xmm3 = A[k,j] */
    
    mulsd %xmm3, %xmm2             /* xmm2 = A[i,j] * A[k,j] */
    addsd %xmm2, %xmm1             /* xmm1 += A[i,j] * A[k,j] */
    
    inc %r8
    jmp .Linner_sum_loop
    
.Linner_sum_done:
    subsd %xmm1, %xmm0         /* xmm0 = A[i,k] - sum */
    
    /* A[i,k] = A[i,k] / A[k,k] */
    /* Get A[k,k] */
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm2   /* xmm2 = A[k,k] */
    
    divsd %xmm2, %xmm0
    movsd %xmm0, (%r15)        /* Store back A[i,k] */
    
    inc %rbx
    jmp .Linner_loop
    
.Louter_loop_next:
    inc %r14
    jmp .Louter_loop
    
.Lnot_positive:
    /* Return k+1 */
    mov %r14, %rax
    inc %rax
    jmp .Ldone
    
.Lreturn:
    xor %rax, %rax
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
