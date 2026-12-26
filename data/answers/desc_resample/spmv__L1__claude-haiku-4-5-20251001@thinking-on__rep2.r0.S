.globl spmv
.type spmv, @function
spmv:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    
    mov 16(%rbp), %r10        # r10 = y pointer
    
    xor %rax, %rax            # rax = i = 0 (row counter)
    
.row_loop:
    cmp %rdi, %rax            # if (i >= nrows) exit
    jge .done
    
    pxor %xmm0, %xmm0         # xmm0 = sum = 0.0
    
    # Get row boundaries: rowptr[i] and rowptr[i+1]
    mov (%rdx, %rax, 8), %r12 # r12 = rowptr[i]
    mov 8(%rdx, %rax, 8), %r13 # r13 = rowptr[i+1]
    
    # Check if row is empty
    cmp %r12, %r13
    jle .store_result
    
    # Initialize k = rowptr[i]
    mov %r12, %r11
    
.inner_loop:
    cmp %r13, %r11            # if (k >= rowptr[i+1]) exit inner loop
    jge .store_result
    
    # Load col[k] into rsi
    mov (%rcx, %r11, 8), %rsi
    
    # Load val[k] into xmm1
    movsd (%r8, %r11, 8), %xmm1
    
    # Load x[col[k]] into xmm2
    movsd (%r9, %rsi, 8), %xmm2
    
    # Compute val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    
    # Accumulate into sum
    addsd %xmm1, %xmm0
    
    # Next non-zero
    inc %r11
    jmp .inner_loop
    
.store_result:
    # Store y[i] = sum
    movsd %xmm0, (%r10, %rax, 8)
    
    # Next row
    inc %rax
    jmp .row_loop
    
.done:
    pop %r13
    pop %r12
    pop %rbp
    ret

.size spmv, .-spmv
