.global lu

/*
 * long lu(long n, double *A, long *ipiv)
 * rdi = n
 * rsi = A
 * rdx = ipiv
 *
 * Returns in rax: first zero column k+1, or 0 if none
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
    xor %r15, %r15        /* r15 = result (0 initially) */
    
    /* Loop k = 0 to n-1 */
    xor %r8, %r8          /* r8 = k */
    
.L_col_loop:
    cmp %r8, %r12
    jle .L_done
    
    /* Find pivot in column k, rows k to n-1 */
    mov %r8, %r9          /* r9 = max_row = k */
    
    /* Compute offset of A[k*n + k] */
    mov %r8, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm0
    
    /* Compute absolute value */
    movsd %xmm0, %xmm1
    andpd .L_abs_mask(%rip), %xmm1  /* xmm1 = |A[k*n + k]| */
    
    mov %r8, %r10
    add $1, %r10          /* r10 = k + 1 */
    
.L_pivot_loop:
    cmp %r10, %r12
    jge .L_pivot_done
    
    /* Check A[r10*n + k] */
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm0
    
    /* Compute absolute value */
    movsd %xmm0, %xmm2
    andpd .L_abs_mask(%rip), %xmm2
    
    /* Compare xmm2 with xmm1 */
    comisd %xmm1, %xmm2
    jbe .L_pivot_next
    
    /* Update max */
    mov %r10, %r9
    movsd %xmm2, %xmm1
    
.L_pivot_next:
    add $1, %r10
    jmp .L_pivot_loop
    
.L_pivot_done:
    /* Check if max_val is zero */
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    je .L_zero_column
    
    /* Store pivot in ipiv[k] */
    mov %r9, (%r14,%r8,8)
    
    /* If r9 != k, swap rows k and r9 */
    cmp %r8, %r9
    je .L_no_swap
    
    /* Swap rows: r10 from 0 to n-1 */
    xor %r10, %r10
    
.L_swap_loop:
    cmp %r10, %r12
    jge .L_swap_done
    
    mov %r8, %rax
    imul %r12, %rax
    add %r10, %rax       /* rax = offset k*n + r10 */
    
    mov %r9, %rbx
    imul %r12, %rbx
    add %r10, %rbx       /* rbx = offset r9*n + r10 */
    
    movsd (%r13,%rax,8), %xmm0
    movsd (%r13,%rbx,8), %xmm2
    movsd %xmm2, (%r13,%rax,8)
    movsd %xmm0, (%r13,%rbx,8)
    
    add $1, %r10
    jmp .L_swap_loop
    
.L_swap_done:
.L_no_swap:
    /* Get diagonal element A[k*n + k] */
    mov %r8, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm1
    
    /* Divide below diagonal and update */
    mov %r8, %r10
    add $1, %r10          /* r10 = k + 1 */
    
.L_update_loop:
    cmp %r10, %r12
    jge .L_next_column
    
    /* Divide A[r10*n + k] by diagonal */
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%rax,8)
    
    /* xmm0 is now the multiplier for this row */
    movsd %xmm0, %xmm2
    
    /* Update row r10: subtract A[r10*n+k] * row k from row r10 */
    /* for columns j = k+1 to n-1 */
    
    mov %r8, %r11
    add $1, %r11          /* r11 = k + 1 */
    
.L_col_update_loop:
    cmp %r11, %r12
    jge .L_update_done_col
    
    /* A[k*n + r11] */
    mov %r8, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm0
    
    /* A[r10*n + r11] */
    mov %r10, %rbx
    imul %r12, %rbx
    add %r11, %rbx
    movsd (%r13,%rbx,8), %xmm3
    
    /* xmm3 -= xmm2 * xmm0 */
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    movsd %xmm3, (%r13,%rbx,8)
    
    add $1, %r11
    jmp .L_col_update_loop
    
.L_update_done_col:
    add $1, %r10
    jmp .L_update_loop
    
.L_next_column:
    add $1, %r8
    jmp .L_col_loop
    
.L_zero_column:
    /* Store current row in ipiv[k] */
    mov %r8, (%r14,%r8,8)
    
    /* Set result to k + 1 if not already set */
    test %r15, %r15
    jnz .L_next_column
    mov %r8, %r15
    add $1, %r15
    jmp .L_next_column
    
.L_done:
    mov %r15, %rax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 16
.L_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
