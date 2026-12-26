.globl lu
.type lu, @function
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
    xor %r15, %r15        /* r15 = return value (0 if no zero pivot) */
    
    xor %rbx, %rbx        /* rbx = k (current column) */
    
.Lloop_k:
    cmp %rbx, %r12
    jle .Ldone
    
    /* Find pivot row for column k: row with max |A[i,k]| for i >= k */
    mov %rbx, %r8         /* r8 = pivot row index, start with k */
    
    /* Get |A[k,k]| */
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea 0(%r13, %rax, 8), %rcx
    movsd (%rcx), %xmm2
    andpd .Lsign_mask(%rip), %xmm2  /* xmm2 = |A[k,k]| */
    
    /* Search for max in column k from k+1 to n-1 */
    mov %rbx, %r9
    inc %r9
    
.Lloop_pivot:
    cmp %r9, %r12
    jge .Lpivot_done
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea 0(%r13, %rax, 8), %rcx
    movsd (%rcx), %xmm0
    andpd .Lsign_mask(%rip), %xmm0  /* xmm0 = |A[r9,k]| */
    
    /* Compare xmm0 with xmm2: if xmm0 > xmm2, update pivot */
    ucomisd %xmm2, %xmm0
    jbe .Lno_update_pivot
    movsd %xmm0, %xmm2
    mov %r9, %r8
    
.Lno_update_pivot:
    inc %r9
    jmp .Lloop_pivot
    
.Lpivot_done:
    mov %r8, (%r14, %rbx, 8)   /* ipiv[k] = r8 */
    
    /* Swap rows k and r8 if needed */
    cmp %r8, %rbx
    je .Lno_swap
    
    xor %r9, %r9
.Lloop_swap:
    cmp %r9, %r12
    jge .Lno_swap
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax
    lea 0(%r13, %rax, 8), %rcx
    
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    lea 0(%r13, %rax, 8), %r10
    
    movsd (%rcx), %xmm0
    movsd (%r10), %xmm1
    movsd %xmm1, (%rcx)
    movsd %xmm0, (%r10)
    
    inc %r9
    jmp .Lloop_swap
    
.Lno_swap:
    /* Get pivot value A[k,k] */
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea 0(%r13, %rax, 8), %rcx
    movsd (%rcx), %xmm0
    
    /* Check for zero pivot */
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lzero_pivot
    
    /* Compute 1/pivot */
    movsd .Lone(%rip), %xmm1
    divsd %xmm0, %xmm1    /* xmm1 = 1/A[k,k] */
    
    /* Divide column k below diagonal by pivot */
    mov %rbx, %r9
    inc %r9
    
.Lloop_div:
    cmp %r9, %r12
    jge .Ldiv_done
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea 0(%r13, %rax, 8), %rcx
    
    movsd (%rcx), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rcx)
    
    inc %r9
    jmp .Lloop_div
    
.Ldiv_done:
    /* Update submatrix A[i,j] -= A[i,k] * A[k,j] for i,j > k */
    mov %rbx, %r9
    inc %r9
    
.Lloop_i:
    cmp %r9, %r12
    jge .Lnext_k
    
    mov %rbx, %r10
    inc %r10
    
.Lloop_j:
    cmp %r10, %r12
    jge .Lnext_i
    
    /* Load A[i,k] */
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea 0(%r13, %rax, 8), %rcx
    movsd (%rcx), %xmm0
    
    /* Load A[k,j] */
    mov %rbx, %rax
    imul %r12, %rax
    add %r10, %rax
    lea 0(%r13, %rax, 8), %rcx
    movsd (%rcx), %xmm1
    
    /* Compute A[i,k] * A[k,j] */
    mulsd %xmm0, %xmm1
    
    /* Load A[i,j] */
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    lea 0(%r13, %rax, 8), %rcx
    movsd (%rcx), %xmm0
    
    /* A[i,j] -= A[i,k] * A[k,j] */
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rcx)
    
    inc %r10
    jmp .Lloop_j
    
.Lnext_i:
    inc %r9
    jmp .Lloop_i
    
.Lzero_pivot:
    /* Set return value to k+1 if not already set */
    cmp $0, %r15
    jne .Lnext_k
    mov %rbx, %r15
    inc %r15
    
.Lnext_k:
    inc %rbx
    jmp .Lloop_k
    
.Ldone:
    mov %r15, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.Lsign_mask:
    .quad 0x7FFFFFFFFFFFFFFF
.Lone:
    .quad 0x3FF0000000000000
