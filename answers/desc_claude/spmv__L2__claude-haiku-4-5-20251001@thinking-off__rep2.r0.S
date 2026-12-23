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
    
    /* Get y pointer from stack */
    mov r10, [rsp + 8]
    
    /* rax will be the row index */
    xor rax, rax
    
    /* Loop over each row */
    .L_row_loop:
    cmp rax, rdi
    jge .L_done
    
    /* Initialize y[rax] = 0.0 */
    pxor xmm0, xmm0
    
    /* Get start and end indices for this row */
    mov r11, [rdx + rax * 8]           /* rowptr[rax] */
    mov r12, [rdx + rax * 8 + 8]       /* rowptr[rax+1] */
    
    /* rbx will iterate through nonzeros in this row */
    mov rbx, r11
    
    /* Loop over nonzeros in row */
    .L_nnz_loop:
    cmp rbx, r12
    jge .L_row_end
    
    /* Get column index: col[rbx] */
    mov r13, [rcx + rbx * 8]
    
    /* Get value: val[rbx] */
    movsd xmm1, [r8 + rbx * 8]
    
    /* Get x[col[rbx]] */
    movsd xmm2, [r9 + r13 * 8]
    
    /* Multiply val[rbx] * x[col[rbx]] */
    mulsd xmm1, xmm2
    
    /* Accumulate into xmm0 */
    addsd xmm0, xmm1
    
    /* Next nonzero */
    inc rbx
    jmp .L_nnz_loop
    
    .L_row_end:
    /* Store y[rax] = accumulated value */
    movsd [r10 + rax * 8], xmm0
    
    /* Next row */
    inc rax
    jmp .L_row_loop
    
    .L_done:
    ret
