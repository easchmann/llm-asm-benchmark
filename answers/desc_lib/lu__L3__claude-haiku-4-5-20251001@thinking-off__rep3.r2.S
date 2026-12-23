.globl lu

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
    sub $8, %rsp           /* Align stack to 16 bytes */
    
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
    
    /* Get |A[k*n + k]| */
    mov %r8, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm1
    andpd .L_abs_mask(%rip), %xmm1  /* xmm1 = |A[k*n + k]| */
    
    mov %r8, %r10
    add $1, %r10          /* r10 = k + 1 */
    
.L_pivot_loop:
    cmp %r10, %r12
    jge .L_pivot_done
    
    /* Get |A[r10*n + k]| */
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm0
    andpd .L_abs_mask(%rip), %xmm0  /* xmm0 = |A[r10*n + k]| */
    
    /* Compare: is xmm0 > xmm1? */
    comisd %xmm0, %xmm1
    jae .L_pivot_next       /* if xmm1 >= xmm0, continue */
    
    /* xmm0 > xmm1, update max */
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
    
    /* Store pivot row in ipiv[k] */
    mov %r9, (%r14,%r8,8)
    
    /* If r9 != k, swap rows k and r9 */
    cmp %r8, %r9
    je .L_no_swap
    
    /* Swap rows: for each column j from 0 to n-1 */
    xor %r10, %r10
    
.L_swap_loop:
    cmp %r10, %r12
    jge .L_swap_done
    
    /* Offset of A[k*n + r10] */
    mov %r8, %rax
    imul %r12, %rax
    add %r10, %rax
    
    /* Offset of A[r9*n + r10] */
    mov %r9, %rbx
    imul %r12, %rbx
    add %r10, %rbx
    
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
    
    /* Divide below diagonal and update rows */
    mov %r8, %r10
    add $1, %r10          /* r10 = k + 1 (first row to update) */
    
.L_update_rows:
    cmp %r10, %r12
    jge .L_next_column
    
    /* Get multiplier: A[r10*n + k] / A[k*n + k] */
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%rax,8)  /* Store back the divided value */
    
    /* xmm0 = multiplier */
    movsd %xmm0, %xmm2
    
    /* Update columns to the right: j from k+1 to n-1 */
    mov %r8, %r11
    add $1, %r11          /* r11 = k + 1 */
    
.L_update_cols:
    cmp %r11, %r12
    jge .L_rows_done
    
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
    
    /* A[r10*n + r11] -= multiplier * A[k*n + r11] */
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    movsd %xmm3, (%r13,%rbx,8)
    
    add $1, %r11
    jmp .L_update_cols
    
.L_rows_done:
    add $1, %r10
    jmp .L_update_rows
    
.L_next_column:
    add $1, %r8
    jmp .L_col_loop
    
.L_zero_column:
    /* Store k in ipiv[k] */
    mov %r8, (%r14,%r8,8)
    
    /* Set result to k + 1 if not already set */
    test %r15, %r15
    jnz .L_skip_set_result
    mov %r8, %r15
    add $1, %r15
    
.L_skip_set_result:
    add $1, %r8
    jmp .L_col_loop
    
.L_done:
    mov %r15, %rax
    
    add $8, %rsp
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
