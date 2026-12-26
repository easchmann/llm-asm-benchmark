.globl spmv
.type spmv, @function
spmv:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (from System V calling convention)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Save arguments
    mov %rdi, %r12      # r12 = nrows
    mov %rsi, %r13     # r13 = ncols
    mov %rdx, %r14     # r14 = rowptr
    mov %rcx, %r15     # r15 = col
    mov %r8, %rbx      # rbx = val
    mov %r9, %rbp      # rbp = x
    mov 32(%rsp), %r8  # r8 = y (return address is at rsp, then we pushed 6 registers + 8 bytes = 56 bytes, so y is at rsp+56-24=rsp+32)
    
    xor %r10, %r10     # r10 = i (row index)
    
.loop_rows:
    cmp %r10, %r12
    jle .done
    
    # Get row start and end
    mov (%r14, %r10, 8), %rax   # rax = rowptr[i]
    mov 8(%r14, %r10, 8), %rcx  # rcx = rowptr[i+1]
    
    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0          # xmm0 = 0.0
    
    # Check if row is empty
    cmp %rax, %rcx
    je .store_result
    
    mov %rax, %r11              # r11 = k (current position in col/val arrays)
    
.loop_elements:
    cmp %r11, %rcx
    jge .store_result
    
    # Load col[k]
    mov (%r15, %r11, 8), %rsi   # rsi = col[k]
    
    # Load val[k]
    movsd (%rbx, %r11, 8), %xmm1 # xmm1 = val[k]
    
    # Load x[col[k]]
    movsd (%rbp, %rsi, 8), %xmm2 # xmm2 = x[col[k]]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1          # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0          # xmm0 += val[k] * x[col[k]]
    
    inc %r11
    jmp .loop_elements
    
.store_result:
    # Store result: y[i] = xmm0
    movsd %xmm0, (%r8, %r10, 8)
    
    inc %r10
    jmp .loop_rows
    
.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
