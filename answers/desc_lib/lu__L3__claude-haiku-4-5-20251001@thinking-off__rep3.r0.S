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
    
    /* rdi = n, rsi = A, rdx = ipiv */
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
    movsd (%r13,%r8,8), %xmm0    /* xmm0 = A[k*n + k] */
    call .L_abs_xmm0
    movsd %xmm0, %xmm1    /* xmm1 = max_val */
    
    mov %r8, %r10
    add $1, %r10          /* r10 = k + 1 */
    
.L_pivot_loop:
    cmp %r10, %r12
    jle .L_pivot_done
    
    /* Check A[r10*n + k] */
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm0
    call .L_abs_xmm0
    
    /* Compare xmm0 with xmm1 */
    comisd %xmm1, %xmm0
    jbe .L_pivot_next
    
    /* Update max */
    mov %r10, %r9
    movsd %xmm0, %xmm1
    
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
    jle .L_swap_done
    
    mov %r8, %rax
    imul %r12, %rax
    add %r10, %rax       /* rax = k*n + r10 */
    
    mov %r9, %rbx
    imul %r12, %rbx
    add %r10, %rbx       /* rbx = r9*n + r10 */
    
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
    jle .L_next_column
    
    /* Divide A[r10*n + k] by diagonal */
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%rax,8)
    
    /* Update row r10: subtract A[r10*n+k] * row k from row r10 */
    /* for columns j = k+1 to n-1 */
    movsd (%r13,%rax,8), %xmm2   /* xmm2 = A[r10*n + k] (the multiplier) */
    
    mov %r8, %r11
    add $1, %r11          /* r11 = k + 1 */
    
.L_col_update_loop:
    cmp %r11, %r12
    jle .L_update_done_col
    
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
    mov %r8, %r15
    add $1, %r15
    jmp .L_done
    
.L_done:
    mov %r15, %rax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Helper: compute absolute value of xmm0 (double) */
.L_abs_xmm0:
    movq $0x7fffffffffffffff, %rax
    movq %rax, %xmm2
    andpd %xmm2, %xmm0
    ret
