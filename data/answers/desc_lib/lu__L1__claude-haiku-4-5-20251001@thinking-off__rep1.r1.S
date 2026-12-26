.globl lu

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
    xor %r15, %r15        /* r15 = info (starts at 0) */
    
    xor %rbx, %rbx        /* rbx = k (column index) */
    
.loop_k:
    cmp %rbx, %r12
    jle .end_loop_k
    
    /* Find pivot: max |A[i][k]| for i in [k, n) */
    mov %rbx, %rax        /* rax = p (pivot row starts at k) */
    
    /* Load |A[k][k]| into xmm0 */
    mov %rbx, %r8
    imul %r12, %r8
    add %rbx, %r8         /* r8 = k*n + k */
    movsd (%r13, %r8, 8), %xmm0
    andpd .abs_mask(%rip), %xmm0  /* Get absolute value */
    
    mov %rbx, %rcx        /* rcx = i (start from k+1) */
    lea 1(%rcx), %rcx
    
.loop_pivot:
    cmp %r12, %rcx
    jge .end_loop_pivot
    
    /* Compute index of A[i][k] */
    mov %rcx, %r8
    imul %r12, %r8
    add %rbx, %r8         /* r8 = i*n + k */
    movsd (%r13, %r8, 8), %xmm1
    andpd .abs_mask(%rip), %xmm1  /* Get absolute value */
    
    comisd %xmm1, %xmm0
    jae .skip_pivot_update   /* if |A[p][k]| >= |A[i][k]|, continue */
    
    /* Update pivot: p = i, and xmm0 = |A[i][k]| */
    mov %rcx, %rax
    movsd %xmm1, %xmm0
    
.skip_pivot_update:
    inc %rcx
    jmp .loop_pivot
    
.end_loop_pivot:
    /* ipiv[k] = p */
    mov %rax, (%r14, %rbx, 8)
    
    /* Load A[p][k] */
    mov %rax, %r8
    imul %r12, %r8
    add %rbx, %r8         /* r8 = p*n + k */
    movsd (%r13, %r8, 8), %xmm0
    
    /* Check if A[p][k] != 0 */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    je .zero_pivot
    
    /* Swap rows k and p if k != p */
    cmp %rax, %rbx
    je .no_swap
    
    mov %rbx, %rcx        /* rcx = j (column loop) */
.loop_swap:
    cmp %r12, %rcx
    jge .end_swap
    
    /* Swap A[k][j] and A[p][j] */
    mov %rbx, %r8
    imul %r12, %r8
    add %rcx, %r8         /* r8 = k*n + j */
    
    mov %rax, %r9
    imul %r12, %r9
    add %rcx, %r9         /* r9 = p*n + j */
    
    movsd (%r13, %r8, 8), %xmm1
    movsd (%r13, %r9, 8), %xmm2
    movsd %xmm2, (%r13, %r8, 8)
    movsd %xmm1, (%r13, %r9, 8)
    
    inc %rcx
    jmp .loop_swap
    
.end_swap:
.no_swap:
    
    /* Divide A[i][k] by A[k][k] for i > k */
    mov %rbx, %rcx        /* rcx = i (start from k+1) */
    lea 1(%rcx), %rcx
    
.loop_divide:
    cmp %r12, %rcx
    jge .end_divide
    
    mov %rcx, %r8
    imul %r12, %r8
    add %rbx, %r8         /* r8 = i*n + k */
    movsd (%r13, %r8, 8), %xmm1
    
    /* xmm1 / xmm0 */
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13, %r8, 8)
    
    inc %rcx
    jmp .loop_divide
    
.end_divide:
    
    /* Update submatrix: A[i][j] -= A[i][k] * A[k][j] for i,j > k */
    mov %rbx, %rcx        /* rcx = i (start from k+1) */
    lea 1(%rcx), %rcx
    
.loop_i:
    cmp %r12, %rcx
    jge .end_loop_i
    
    /* Load A[i][k] once per row */
    mov %rcx, %r8
    imul %r12, %r8
    add %rbx, %r8         /* r8 = i*n + k */
    movsd (%r13, %r8, 8), %xmm2  /* xmm2 = A[i][k] */
    
    mov %rbx, %r9         /* r9 = j (start from k+1) */
    lea 1(%r9), %r9
    
.loop_j:
    cmp %r12, %r9
    jge .end_loop_j
    
    /* A[i][j] -= A[i][k] * A[k][j] */
    mov %rcx, %r10
    imul %r12, %r10
    add %r9, %r10         /* r10 = i*n + j */
    movsd (%r13, %r10, 8), %xmm1
    
    mov %rbx, %r11
    imul %r12, %r11
    add %r9, %r11         /* r11 = k*n + j */
    movsd (%r13, %r11, 8), %xmm3
    
    mulsd %xmm2, %xmm3    /* xmm3 = A[i][k] * A[k][j] */
    subsd %xmm3, %xmm1    /* xmm1 = A[i][j] - A[i][k] * A[k][j] */
    movsd %xmm1, (%r13, %r10, 8)
    
    inc %r9
    jmp .loop_j
    
.end_loop_j:
    inc %rcx
    jmp .loop_i
    
.end_loop_i:
    inc %rbx
    jmp .loop_k
    
.zero_pivot:
    /* A[p][k] == 0 and info == 0, set info = k + 1 */
    cmp $0, %r15
    jne .skip_set_info
    lea 1(%rbx), %r15
.skip_set_info:
    
    /* Still need to update submatrix even though pivot is zero */
    mov %rbx, %rcx        /* rcx = i (start from k+1) */
    lea 1(%rcx), %rcx
    
.loop_i_zero:
    cmp %r12, %rcx
    jge .end_loop_i_zero
    
    mov %rcx, %r8
    imul %r12, %r8
    add %rbx, %r8         /* r8 = i*n + k */
    movsd (%r13, %r8, 8), %xmm2  /* xmm2 = A[i][k] */
    
    mov %rbx, %r9         /* r9 = j (start from k+1) */
    lea 1(%r9), %r9
    
.loop_j_zero:
    cmp %r12, %r9
    jge .end_loop_j_zero
    
    mov %rcx, %r10
    imul %r12, %r10
    add %r9, %r10         /* r10 = i*n + j */
    movsd (%r13, %r10, 8), %xmm1
    
    mov %rbx, %r11
    imul %r12, %r11
    add %r9, %r11         /* r11 = k*n + j */
    movsd (%r13, %r11, 8), %xmm3
    
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm1, (%r13, %r10, 8)
    
    inc %r9
    jmp .loop_j_zero
    
.end_loop_j_zero:
    inc %rcx
    jmp .loop_i_zero
    
.end_loop_i_zero:
    inc %rbx
    jmp .loop_k
    
.end_loop_k:
    mov %r15, %rax        /* Return info */
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 16
.abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
