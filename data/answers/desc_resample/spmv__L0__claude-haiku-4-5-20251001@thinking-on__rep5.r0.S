.globl spmv
spmv:
    # Preserve callee-saved registers
    push %r15
    push %r14
    push %r13
    push %r12
    
    # Get y pointer from stack (7th argument at rsp+40 after 4 pushes)
    mov 40(%rsp), %rax
    
    # Check if nrows <= 0
    test %rdi, %rdi
    jle .done
    
    # i = 0
    xor %r10, %r10
    
.row_loop:
    # Check i < nrows
    cmp %r10, %rdi
    jge .done
    
    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx, %r10, 8), %r11
    mov 8(%rdx, %r10, 8), %r12
    
    # sum = 0.0
    pxor %xmm0, %xmm0
    
    # Check if row is empty (rowptr[i] >= rowptr[i+1])
    cmp %r11, %r12
    jge .store
    
    # k = rowptr[i]
    mov %r11, %r13
    
.inner_loop:
    # Check k < rowptr[i+1]
    cmp %r13, %r12
    jge .store
    
    # Load col[k]
    mov (%rcx, %r13, 8), %r14
    
    # Load val[k] and x[col[k]]
    movsd (%r8, %r13, 8), %xmm1
    movsd (%r9, %r14, 8), %xmm2
    
    # sum += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Next element
    inc %r13
    jmp .inner_loop
    
.store:
    # Store y[i] = sum
    movsd %xmm0, (%rax, %r10, 8)
    
    # Next row
    inc %r10
    jmp .row_loop
    
.done:
    # Restore callee-saved registers
    pop %r12
    pop %r13
    pop %r14
    pop %r15
    ret
