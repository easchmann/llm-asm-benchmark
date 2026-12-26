/* LU factorization with partial pivoting */
.globl lu
.text
.align 16

lu:
    /* Arguments:
       rdi = n
       rsi = A (pointer to double array)
       rdx = ipiv (pointer to long array)
    */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12      /* r12 = n */
    mov %rsi, %r13      /* r13 = A */
    mov %rdx, %r14      /* r14 = ipiv */
    xor %r15d, %r15d    /* r15d = info = 0 */
    
    /* Loop over columns k from 0 to n-1 */
    xor %rbx, %rbx      /* rbx = k */
    
.Lk_loop:
    cmp %rbx, %r12
    jle .Lk_done
    
    /* Find pivot: p = k */
    mov %rbx, %r8       /* r8 = p = k */
    
    /* Find row with max absolute value in column k */
    mov %rbx, %r9
    inc %r9             /* r9 = i = k + 1 */
    
.Lpivot_loop:
    cmp %r9, %r12
    jge .Lpivot_done
    
    /* Compute offsets for A[p*n+k] and A[i*n+k] */
    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax      /* rax = p*n + k */
    shl $3, %rax        /* offset in bytes */
    
    mov %r9, %rcx
    imul %r12, %rcx
    add %rbx, %rcx      /* rcx = i*n + k */
    shl $3, %rcx        /* offset in bytes */
    
    /* Load A[p*n+k] and A[i*n+k] */
    movsd (%r13,%rax), %xmm0
    movsd (%r13,%rcx), %xmm1
    
    /* Take absolute values */
    movsd .Lneg_mask(%rip), %xmm2
    andpd %xmm2, %xmm0
    andpd %xmm2, %xmm1
    
    /* Compare |A[i*n+k]| > |A[p*n+k]| */
    comisd %xmm0, %xmm1
    jbe .Lpivot_no_swap
    mov %r9, %r8        /* p = i */
    
.Lpivot_no_swap:
    inc %r9
    jmp .Lpivot_loop
    
.Lpivot_done:
    /* ipiv[k] = p */
    mov %r8, (%r14,%rbx,8)
    
    /* Compute offset for A[p*n+k] */
    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax      /* rax = p*n + k */
    shl $3, %rax
    
    /* Load A[p*n+k] */
    movsd (%r13,%rax), %xmm0
    
    /* Check if A[p*n+k] != 0.0 */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lzero_pivot
    
    /* Swap rows k and p if p != k */
    cmp %r8, %rbx
    je .Lno_row_swap
    
    /* Swap rows k and p */
    xor %r10, %r10      /* r10 = j = 0 */
    
.Lrow_swap_loop:
    cmp %r10, %r12
    jge .Lrow_swap_done
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r10, %rax
    shl $3, %rax        /* offset A[k*n+j] */
    
    mov %r8, %rcx
    imul %r12, %rcx
    add %r10, %rcx
    shl $3, %rcx        /* offset A[p*n+j] */
    
    movsd (%r13,%rax), %xmm0
    movsd (%r13,%rcx), %xmm1
    movsd %xmm1, (%r13,%rax)
    movsd %xmm0, (%r13,%rcx)
    
    inc %r10
    jmp .Lrow_swap_loop
    
.Lrow_swap_done:
.Lno_row_swap:
    
    /* Divide column k below diagonal by A[k*n+k] */
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm0    /* A[k*n+k] */
    
    mov %rbx, %r10
    inc %r10            /* r10 = i = k + 1 */
    
.Ldiv_loop:
    cmp %r10, %r12
    jge .Ldiv_done
    
    mov %r10, %rax
    imul %r12, %rax
    add %rbx, %rax
    shl $3, %rax
    
    movsd (%r13,%rax), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax)
    
    inc %r10
    jmp .Ldiv_loop
    
.Ldiv_done:
    jmp .Lupdate_matrix
    
.Lzero_pivot:
    /* if (!info) info = k + 1 */
    test %r15d, %r15d
    jnz .Lupdate_matrix
    mov %rbx, %r15
    inc %r15
    
.Lupdate_matrix:
    /* Update trailing submatrix */
    mov %rbx, %r10
    inc %r10            /* r10 = i = k + 1 */
    
.Lmat_i_loop:
    cmp %r10, %r12
    jge .Lmat_i_done
    
    mov %rbx, %r11
    inc %r11            /* r11 = j = k + 1 */
    
.Lmat_j_loop:
    cmp %r11, %r12
    jge .Lmat_j_done
    
    /* Compute A[i*n+j] -= A[i*n+k] * A[k*n+j] */
    
    /* Load A[i*n+k] */
    mov %r10, %rax
    imul %r12, %rax
    add %rbx, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm0
    
    /* Load A[k*n+j] */
    mov %rbx, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm1
    
    /* Multiply */
    mulsd %xmm1, %xmm0
    
    /* Load A[i*n+j] */
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm1
    
    /* Subtract */
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax)
    
    inc %r11
    jmp .Lmat_j_loop
    
.Lmat_j_done:
    inc %r10
    jmp .Lmat_i_loop
    
.Lmat_i_done:
    inc %rbx
    jmp .Lk_loop
    
.Lk_done:
    /* Return info */
    mov %r15d, %eax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lneg_mask:
    .quad 0x7FFFFFFFFFFFFFFF  /* Mask for absolute value */
