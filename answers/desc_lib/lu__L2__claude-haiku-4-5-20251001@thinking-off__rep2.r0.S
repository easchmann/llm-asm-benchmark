/* x86-64 assembly implementation of LU factorization with partial pivoting */
.globl lu
.type lu, @function

lu:
    /* Arguments:
     * rdi = n
     * rsi = A (pointer to matrix)
     * rdx = ipiv (pointer to pivot indices)
     */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = A */
    mov %rdx, %r14           /* r14 = ipiv */
    
    xor %r15, %r15           /* r15 = return value (first singular column) */
    
    /* Main loop: for k = 0 to n-1 */
    xor %rbx, %rbx           /* rbx = k */
    
.loop_k:
    cmp %rbx, %r12
    jle .done_loop
    
    /* Find pivot: max |A[i*n + k]| for i >= k */
    mov %rbx, %rcx           /* rcx = i = k */
    mov %rbx, %r8            /* r8 = ipiv_k = k */
    
    /* Load A[k*n + k] */
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm0   /* xmm0 = A[k*n + k] */
    callq .fabs_xmm0        /* xmm0 = |A[k*n + k]| */
    movsd %xmm0, -8(%rbp)   /* store max value */
    
    mov %rbx, %rcx
    add $1, %rcx            /* rcx = i = k + 1 */
    
.loop_pivot:
    cmp %rcx, %r12
    jle .pivot_done
    
    /* Load A[i*n + k] */
    mov %rcx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm1   /* xmm1 = A[i*n + k] */
    callq .fabs_xmm1        /* xmm1 = |A[i*n + k]| */
    
    /* Compare with current max */
    movsd -8(%rbp), %xmm0
    ucomisd %xmm0, %xmm1
    jbe .skip_pivot_update
    
    /* Update max and ipiv_k */
    movsd %xmm1, -8(%rbp)
    mov %rcx, %r8           /* r8 = ipiv_k = i */
    
.skip_pivot_update:
    add $1, %rcx
    jmp .loop_pivot
    
.pivot_done:
    /* Store ipiv[k] = ipiv_k */
    mov %r8, (%r14, %rbx, 8)
    
    /* Check if pivot is zero */
    movsd -8(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp .zero_pivot
    je .zero_pivot
    
    /* Swap rows k and ipiv_k if different */
    cmp %r8, %rbx
    je .no_swap
    
    /* Swap rows k and ipiv_k */
    mov $0, %rcx            /* rcx = j = 0 */
.swap_loop:
    cmp %rcx, %r12
    jle .no_swap
    
    /* Swap A[k*n + j] and A[ipiv_k*n + j] */
    mov %rbx, %rax
    imul %r12, %rax
    add %rcx, %rax
    
    mov %r8, %r9
    imul %r12, %r9
    add %rcx, %r9
    
    movsd (%r13, %rax, 8), %xmm0
    movsd (%r13, %r9, 8), %xmm1
    movsd %xmm1, (%r13, %rax, 8)
    movsd %xmm0, (%r13, %r9, 8)
    
    add $1, %rcx
    jmp .swap_loop
    
.no_swap:
    /* Divide column k below diagonal by pivot */
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm2   /* xmm2 = A[k*n + k] */
    
    mov %rbx, %rcx
    add $1, %rcx            /* rcx = i = k + 1 */
    
.divide_loop:
    cmp %rcx, %r12
    jle .divide_done
    
    mov %rcx, %rax
    imul %r12, %rax
    add %rbx, %rax
    
    movsd (%r13, %rax, 8), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%r13, %rax, 8)
    
    add $1, %rcx
    jmp .divide_loop
    
.divide_done:
    /* Update submatrix */
    mov %rbx, %rcx
    add $1, %rcx            /* rcx = i = k + 1 */
    
.update_i_loop:
    cmp %rcx, %r12
    jle .update_done
    
    mov %rbx, %r9
    add $1, %r9             /* r9 = j = k + 1 */
    
.update_j_loop:
    cmp %r9, %r12
    jle .update_i_next
    
    /* A[i*j] -= A[i*k] * A[k*j] */
    mov %rcx, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r13, %rax, 8), %xmm0   /* xmm0 = A[i*j] */
    
    mov %rcx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm1   /* xmm1 = A[i*k] */
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r13, %rax, 8), %xmm2   /* xmm2 = A[k*j] */
    
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    mov %rcx, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    add $1, %r9
    jmp .update_j_loop
    
.update_i_next:
    add $1, %rcx
    jmp .update_i_loop
    
.update_done:
    add $1, %rbx
    jmp .loop_k
    
.zero_pivot:
    /* First zero pivot found at column k */
    cmp $0, %r15
    jne .done_loop
    mov %rbx, %r15
    add $1, %r15
    
    add $1, %rbx
    jmp .loop_k
    
.done_loop:
    /* If no zero pivot found, return 0 */
    mov %r15, %rax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.fabs_xmm0:
    /* Take absolute value of xmm0 */
    movq $0x7fffffffffffffff, %rax
    movq %rax, %xmm7
    andpd %xmm7, %xmm0
    ret

.fabs_xmm1:
    /* Take absolute value of xmm1 */
    movq $0x7fffffffffffffff, %rax
    movq %rax, %xmm7
    andpd %xmm7, %xmm1
    ret
