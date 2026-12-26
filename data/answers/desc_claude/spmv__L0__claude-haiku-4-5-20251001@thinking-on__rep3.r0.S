.globl spmv
.section .text
spmv:
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr (long[nrows+1])
    # rcx = col (long[nnz])
    # r8  = val (double[nnz])
    # r9  = x (double[ncols])
    # rsp+8 = y (double[nrows]) after call, at rbp+16 after setup
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    # Load y pointer from stack (7th argument)
    mov 16(%rbp), %r13
    
    # r10 = row index (i)
    xor %r10, %r10
    
.loop_rows:
    # Check if i < nrows
    cmp %r10, %rdi
    jge .done
    
    # r11 = rowptr[i] (start of row i nonzeros)
    # r12 = rowptr[i+1] (end of row i nonzeros)
    mov (%rdx, %r10, 8), %r11
    mov 8(%rdx, %r10, 8), %r12
    
    # xmm0 = sum (initialized to 0.0)
    xorpd %xmm0, %xmm0
    
.loop_nnz:
    # Check if k < rowptr[i+1]
    cmp %r11, %r12
    jle .store_result
    
    # rbx = col[k] (column index)
    mov (%rcx, %r11, 8), %rbx
    
    # xmm1 = val[k]
    movsd (%r8, %r11, 8), %xmm1
    
    # xmm2 = x[col[k]]
    movsd (%r9, %rbx, 8), %xmm2
    
    # xmm1 = val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    
    # xmm0 += xmm1
    addsd %xmm1, %xmm0
    
    # k++
    inc %r11
    jmp .loop_nnz
    
.store_result:
    # y[i] = sum
    movsd %xmm0, (%r13, %r10, 8)
    
    # i++
    inc %r10
    jmp .loop_rows
    
.done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
