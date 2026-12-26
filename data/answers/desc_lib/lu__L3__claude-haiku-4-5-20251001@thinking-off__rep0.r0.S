.globl lu
.text

/* long lu(long n, double *A, long *ipiv)
 * rdi = n
 * rsi = A (pointer to double array)
 * rdx = ipiv (pointer to long array)
 * return rax = k+1 for first zero column, or 0
 */

lu:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = A */
    mov %rdx, %r14        /* r14 = ipiv */
    xor %r15, %r15        /* r15 = k (current column) */
    xor %rax, %rax        /* rax = result (0 initially) */
    
    /* Main loop: for k = 0 to n-1 */
.L_k_loop:
    cmp %r15, %r12
    jle .L_done
    
    /* Find pivot in column k, rows k to n-1 */
    mov %r15, %rbx        /* rbx = p (pivot row), start with k */
    
    /* offset to A[k, k] = (k*n + k)*8 */
    mov %r15, %rax
    imul %r12, %rax
    add %r15, %rax
    shl $3, %rax
    lea (%r13, %rax), %r8  /* r8 = &A[k, k] */
    
    movsd (%r8), %xmm1
    movapd %xmm1, %xmm0
    call .L_fabs_inline
    movsd %xmm0, %xmm1    /* xmm1 = max_abs = abs(A[k,k]) */
    mov %r15, %rbx        /* rbx = pivot row */
    
    /* Loop through rows k+1 to n-1 */
    mov %r15, %rcx
    inc %rcx
    
.L_find_pivot_loop:
    cmp %rcx, %r12
    jle .L_find_pivot_done
    
    /* offset to A[rcx, k] = (rcx*n + k)*8 */
    mov %rcx, %rax
    imul %r12, %rax
    add %r15, %rax
    shl $3, %rax
    lea (%r13, %rax), %r9  /* r9 = &A[rcx, k] */
    
    movsd (%r9), %xmm0
    call .L_fabs_inline
    
    ucomisd %xmm0, %xmm1
    jae .L_pivot_not_better
    movsd %xmm0, %xmm1
    mov %rcx, %rbx
    
.L_pivot_not_better:
    inc %rcx
    jmp .L_find_pivot_loop
    
.L_find_pivot_done:
    
    /* Check if pivot is zero */
    pxor %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    je .L_zero_column
    
    /* Store pivot row in ipiv[k] */
    mov %rbx, (%r14, %r15, 8)
    
    /* Swap rows k and p if needed */
    cmp %rbx, %r15
    je .L_no_swap
    
    /* Swap rows k and rbx */
    xor %rcx, %rcx
.L_swap_loop:
    cmp %rcx, %r12
    jge .L_swap_done
    
    mov %r15, %rax
    imul %r12, %rax
    add %rcx, %rax
    shl $3, %rax
    lea (%r13, %rax), %r8  /* &A[k, rcx] */
    
    mov %rbx, %rax
    imul %r12, %rax
    add %rcx, %rax
    shl $3, %rax
    lea (%r13, %rax), %r9  /* &A[p, rcx] */
    
    movsd (%r8), %xmm0
    movsd (%r9), %xmm2
    movsd %xmm2, (%r8)
    movsd %xmm0, (%r9)
    
    inc %rcx
    jmp .L_swap_loop
    
.L_swap_done:
.L_no_swap:
    
    /* Get diagonal element A[k, k] */
    mov %r15, %rax
    imul %r12, %rax
    add %r15, %rax
    shl $3, %rax
    lea (%r13, %rax), %r8
    movsd (%r8), %xmm0    /* xmm0 = A[k, k] */
    
    /* Divide entries below diagonal in column k by A[k, k] */
    mov %r15, %rcx
    inc %rcx
    
.L_divide_loop:
    cmp %rcx, %r12
    jge .L_divide_done
    
    mov %rcx, %rax
    imul %r12, %rax
    add %r15, %rax
    shl $3, %rax
    lea (%r13, %rax), %r9  /* &A[rcx, k] */
    
    movsd (%r9), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r9)
    
    inc %rcx
    jmp .L_divide_loop
    
.L_divide_done:
    
    /* Update rows below: for each row i > k, subtract (A[i,k]/A[k,k]) * row k */
    mov %r15, %r10
    inc %r10
    
.L_update_row_loop:
    cmp %r10, %r12
    jge .L_update_row_done
    
    /* Get A[i, k] (already divided) */
    mov %r10, %rax
    imul %r12, %rax
    add %r15, %rax
    shl $3, %rax
    lea (%r13, %rax), %r8  /* &A[i, k] */
    movsd (%r8), %xmm2    /* xmm2 = A[i, k] (multiplier) */
    
    /* Update columns j > k */
    mov %r15, %r11
    inc %r11
    
.L_update_col_loop:
    cmp %r11, %r12
    jge .L_update_col_done
    
    /* Calculate A[k, j] */
    mov %r15, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    lea (%r13, %rax), %r8  /* &A[k, j] */
    movsd (%r8), %xmm0
    
    /* Calculate A[i, j] */
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    lea (%r13, %rax), %r9  /* &A[i, j] */
    movsd (%r9), %xmm1
    
    /* A[i, j] -= A[i, k] * A[k, j] */
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm1, (%r9)
    
    inc %r11
    jmp .L_update_col_loop
    
.L_update_col_done:
    inc %r10
    jmp .L_update_row_loop
    
.L_update_row_done:
    jmp .L_next_column
    
.L_zero_column:
    /* If no result yet, set it to k+1 */
    test %rax, %rax
    jnz .L_next_column
    mov %r15, %rax
    inc %rax
    
.L_next_column:
    inc %r15
    jmp .L_k_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Compute absolute value of xmm0 in place */
.L_fabs_inline:
    push %rax
    lea .L_abs_mask(%rip), %rax
    andpd (%rax), %xmm0
    pop %rax
    ret

.section .rodata
.align 16
.L_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
