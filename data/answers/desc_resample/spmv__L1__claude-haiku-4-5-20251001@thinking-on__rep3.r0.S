.globl spmv
spmv:
    # Arguments (System V x86-64 calling convention):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # rsp+8 (at entry) = y
    
    push %rbx
    push %r10
    push %r11
    push %r12
    
    # r10 = y (from stack at rsp+40 after 4 pushes of 8 bytes each)
    mov 40(%rsp), %r10
    
    # r11 = i (row counter)
    xor %r11, %r11
    
row_loop:
    # Check if i >= nrows
    cmp %r11, %rdi
    jle row_done
    
    # Initialize sum for row i
    xorpd %xmm0, %xmm0
    
    # rbx = rowptr[i] (start of nonzeros in row i)
    mov (%rdx, %r11, 8), %rbx
    
    # r12 = rowptr[i+1] (end of nonzeros in row i)
    mov 8(%rdx, %r11, 8), %r12
    
nnz_loop:
    # Check if k >= rowptr[i+1]
    cmp %rbx, %r12
    jle nnz_done
    
    # rax = col[k] (column index)
    mov (%rcx, %rbx, 8), %rax
    
    # xmm1 = val[k] (matrix value)
    movsd (%r8, %rbx, 8), %xmm1
    
    # xmm2 = x[col[k]] (vector element)
    movsd (%r9, %rax, 8), %xmm2
    
    # xmm0 += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Next nonzero
    inc %rbx
    jmp nnz_loop
    
nnz_done:
    # y[i] = sum
    movsd %xmm0, (%r10, %r11, 8)
    
    # Next row
    inc %r11
    jmp row_loop
    
row_done:
    pop %r12
    pop %r11
    pop %r10
    pop %rbx
    ret
