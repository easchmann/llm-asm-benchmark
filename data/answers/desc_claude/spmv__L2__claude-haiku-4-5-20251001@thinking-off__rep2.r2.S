.globl spmv
.p2align 4
spmv:
    /* Arguments (System V AMD64 ABI):
     * rdi = nrows
     * rsi = ncols
     * rdx = rowptr
     * rcx = col
     * r8 = val
     * r9 = x
     * rsp+8 = y (on stack, this is the 7th argument)
     */
    
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    
    /* Get y pointer from stack (account for 3 pushes = 24 bytes offset) */
    movq 32(%rsp), %r10
    
    /* rax will be the row index */
    xorq %rax, %rax
    
    /* Loop over each row */
.L_row_loop:
    cmpq %rdi, %rax
    jge .L_done
    
    /* Initialize y[rax] = 0.0 */
    pxor %xmm0, %xmm0
    
    /* Get start and end indices for this row */
    movq (%rdx, %rax, 8), %r11         /* rowptr[rax] */
    movq 8(%rdx, %rax, 8), %r12        /* rowptr[rax+1] */
    
    /* rbx will iterate through nonzeros in this row */
    movq %r11, %rbx
    
    /* Loop over nonzeros in row */
.L_nnz_loop:
    cmpq %r12, %rbx
    jge .L_row_end
    
    /* Get column index: col[rbx] */
    movq (%rcx, %rbx, 8), %r13
    
    /* Get value: val[rbx] */
    movsd (%r8, %rbx, 8), %xmm1
    
    /* Get x[col[rbx]] */
    movsd (%r9, %r13, 8), %xmm2
    
    /* Multiply val[rbx] * x[col[rbx]] */
    mulsd %xmm2, %xmm1
    
    /* Accumulate into xmm0 */
    addsd %xmm1, %xmm0
    
    /* Next nonzero */
    incq %rbx
    jmp .L_nnz_loop
    
.L_row_end:
    /* Store y[rax] = accumulated value */
    movsd %xmm0, (%r10, %rax, 8)
    
    /* Next row */
    incq %rax
    jmp .L_row_loop
    
.L_done:
    /* Restore callee-saved registers */
    popq %r13
    popq %r12
    popq %rbx
    ret
