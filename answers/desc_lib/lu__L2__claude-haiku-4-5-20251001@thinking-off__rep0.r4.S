.globl lu
.text

/*
 * long lu(long n, double *A, long *ipiv)
 * rdi = n
 * rsi = A (pointer to double array)
 * rdx = ipiv (pointer to long array)
 */

lu:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = A */
    mov %rdx, %r14           /* r14 = ipiv */
    
    xor %r15, %r15           /* r15 = k (step counter) */
    xor %rbx, %rbx           /* rbx = first zero pivot k+1 (0 if none) */
    
.L_main_loop:
    cmp %r15, %r12
    jge .L_done
    
    /* Find pivot: max |A[i*n + k]| for i >= k */
    mov %r15, %r9            /* r9 = pivot_row = k */
    mov %r15, %r8            /* r8 = i, start at k */
    
    /* Initialize max_abs to |A[k,k]| */
    mov %r15, %rax
    imul %r12, %rax
    add %r15, %rax           /* rax = k*n + k */
    movsd (%r13,%rax,8), %xmm0
    
    /* Convert to absolute value by clearing sign bit */
    movabs $0x7fffffffffffffff, %rcx
    movq %xmm0, %rax
    and %rcx, %rax
    movq %rax, %xmm0         /* xmm0 = fabs(A[k,k]) */
    
    mov %r15, %r8
    add $1, %r8              /* r8 = i = k+1 */
    
.L_pivot_loop:
    cmp %r12, %r8
    jge .L_pivot_found
    
    mov %r8, %rax
    imul %r12, %rax
    add %r15, %rax           /* rax = i*n + k */
    movsd (%r13,%rax,8), %xmm1
    movq %xmm1, %rax
    and %rcx, %rax
    movq %rax, %xmm1         /* xmm1 = fabs(A[i,k]) */
    
    ucomisd %xmm1, %xmm0
    jae .L_pivot_no_update
    
    movsd %xmm1, %xmm0
    mov %r8, %r9             /* r9 = pivot_row = i */
    
.L_pivot_no_update:
    add $1, %r8
    jmp .L_pivot_loop
    
.L_pivot_found:
    mov %r9, (%r14,%r15,8)   /* ipiv[k] = pivot_row */
    
    /* Check if pivot is zero */
    movq %xmm0, %rax
    test %rax, %rax
    jz .L_zero_pivot
    
    /* Swap rows k and pivot_row if different */
    cmp %r15, %r9
    je .L_no_row_swap
    
    mov %r15, %r10           /* r10 = k (row index to swap) */
    mov %r9, %r11            /* r11 = pivot_row (row index to swap) */
    
    xor %r8, %r8             /* r8 = j counter */
    
.L_row_swap_loop:
    cmp %r12, %r8
    jge .L_no_row_swap
    
    /* Swap A[k,j] and A[pivot_row,j] */
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax            /* rax = k*n + j */
    movsd (%r13,%rax,8), %xmm0
    
    mov %r11, %rax
    imul %r12, %rax
    add %r8, %rax            /* rax = pivot_row*n + j */
    movsd (%r13,%rax,8), %xmm1
    
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd %xmm1, (%r13,%rax,8)
    
    mov %r11, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd %xmm0, (%r13,%rax,8)
    
    add $1, %r8
    jmp .L_row_swap_loop
    
.L_no_row_swap:
    
    /* Get pivot value for division */
    mov %r15, %rax
    imul %r12, %rax
    add %r15, %rax           /* rax = k*n + k */
    movsd (%r13,%rax,8), %xmm0    /* xmm0 = pivot */
    
    /* Divide column k below diagonal by pivot */
    mov %r15, %r8
    add $1, %r8              /* r8 = i = k+1 */
    
.L_divide_loop:
    cmp %r12, %r8
    jge .L_eliminate
    
    mov %r8, %rax
    imul %r12, %rax
    add %r15, %rax           /* rax = i*n + k */
    movsd (%r13,%rax,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    add $1, %r8
    jmp .L_divide_loop
    
.L_eliminate:
    
    /* Eliminate: A[i,j] -= A[i,k] * A[k,j] for i > k, j > k */
    mov %r15, %r8
    add $1, %r8              /* r8 = i = k+1 */
    
.L_elim_i_loop:
    cmp %r12, %r8
    jge .L_step_done
    
    mov %r8, %rax
    imul %r12, %rax
    add %r15, %rax           /* rax = i*n + k */
    movsd (%r13,%rax,8), %xmm0    /* xmm0 = A[i,k] (multiplier) */
    
    mov %r15, %r9
    add $1, %r9              /* r9 = j = k+1 */
    
.L_elim_j_loop:
    cmp %r12, %r9
    jge .L_elim_i_next
    
    mov %r15, %rax
    imul %r12, %rax
    add %r9, %rax            /* rax = k*n + j */
    movsd (%r13,%rax,8), %xmm1    /* xmm1 = A[k,j] */
    
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax            /* rax = i*n + j */
    movsd (%r13,%rax,8), %xmm2    /* xmm2 = A[i,j] */
    
    movsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3        /* xmm3 = A[i,k] * A[k,j] */
    subsd %xmm3, %xmm2        /* xmm2 = A[i,j] - A[i,k]*A[k,j] */
    movsd %xmm2, (%r13,%rax,8)
    
    add $1, %r9
    jmp .L_elim_j_loop
    
.L_elim_i_next:
    add $1, %r8
    jmp .L_elim_i_loop
    
.L_step_done:
    add $1, %r15
    jmp .L_main_loop
    
.L_zero_pivot:
    /* Record the first zero pivot if not already recorded */
    test %rbx, %rbx
    jnz .L_continue_zero
    mov %r15, %rbx
    add $1, %rbx             /* rbx = k + 1 */
    
.L_continue_zero:
    add $1, %r15
    jmp .L_main_loop
    
.L_done:
    mov %rbx, %rax           /* return first zero pivot index + 1, or 0 */
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
