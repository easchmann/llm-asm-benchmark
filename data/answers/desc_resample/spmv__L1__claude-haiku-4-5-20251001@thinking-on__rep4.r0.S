.globl spmv
spmv:
    push %rbp
    mov %rsp, %rbp
    
    mov 16(%rbp), %r10    # r10 = y (7th argument on stack)
    
    xor %r11, %r11        # i = 0 (row counter)
    
.row_loop:
    cmp %rdi, %r11        # Compare i with nrows
    jge .done             # If i >= nrows, we're done
    
    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx, %r11, 8), %rax    # rax = rowptr[i]
    mov 8(%rdx, %r11, 8), %r12   # r12 = rowptr[i+1]
    
    # Initialize y[i] = 0.0
    pxor %xmm0, %xmm0
    
    # Check if row is empty (rowptr[i] >= rowptr[i+1])
    cmp %r12, %rax
    jge .store_result
    
    mov %rax, %r13       # r13 = k (element index in col/val arrays)
    
.element_loop:
    cmp %r13, %r12       # Compare k with rowptr[i+1]
    jge .store_result    # If k >= rowptr[i+1], done with this row
    
    # Load col[k]
    mov (%rcx, %r13, 8), %rax
    
    # Load val[k]
    movsd (%r8, %r13, 8), %xmm1
    
    # Load x[col[k]]
    movsd (%r9, %rax, 8), %xmm2
    
    # Compute y[i] += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Advance to next element
    inc %r13
    jmp .element_loop
    
.store_result:
    # Store y[i]
    movsd %xmm0, (%r10, %r11, 8)
    
    # Advance to next row
    inc %r11
    jmp .row_loop
    
.done:
    leave
    ret
