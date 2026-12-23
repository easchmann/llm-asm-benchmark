.globl spmv

spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr (pointer to array of long)
    # rcx = col (pointer to array of long)
    # r8 = val (pointer to array of double)
    # r9 = x (pointer to array of double)
    # rsp+8 = y (pointer to array of double)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp  # Align stack to 16 bytes
    
    # Save arguments in callee-saved registers for easier access
    mov %rdi, %r12      # nrows
    mov %rsi, %r13      # ncols
    mov %rdx, %r14      # rowptr
    mov %rcx, %r15      # col
    mov %r8, %rbx       # val
    mov %r9, %r10       # x
    mov 16(%rbp), %r11  # y (at rsp+8 in the caller's frame, which is rbp+16)
    
    xor %rax, %rax      # i = 0 (row counter)
    
    # Loop over rows
.row_loop:
    cmp %r12, %rax
    jge .done
    
    # Get row start and end indices
    mov (%r14, %rax, 8), %rcx   # rowptr[i]
    mov 8(%r14, %rax, 8), %rdx  # rowptr[i+1]
    
    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0          # sum = 0.0
    
    # Check if row is empty
    cmp %rcx, %rdx
    jle .empty_row
    
    # Loop over nonzeros in this row
    mov %rcx, %rsi              # k = rowptr[i]
    
.nnz_loop:
    cmp %rdx, %rsi
    jge .row_done
    
    # Get column index: col[k]
    mov (%r15, %rsi, 8), %rcx   # column index
    
    # Get value: val[k]
    movsd (%rbx, %rsi, 8), %xmm1
    
    # Get x[col[k]]
    movsd (%r10, %rcx, 8), %xmm2
    
    # Multiply and add to sum
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rsi
    jmp .nnz_loop
    
.row_done:
.empty_row:
    # Store y[i] = sum
    movsd %xmm0, (%r11, %rax, 8)
    
    inc %rax
    jmp .row_loop
    
.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
