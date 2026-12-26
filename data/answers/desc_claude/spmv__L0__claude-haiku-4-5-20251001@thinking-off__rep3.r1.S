.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V x86-64 calling convention):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (7th argument on stack, after return address)
    
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp
    
    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments in callee-saved registers
    mov %rdi, %r12      # r12 = nrows
    mov %rdx, %r13     # r13 = rowptr
    mov %rcx, %r14     # r14 = col
    mov %r8, %r15      # r15 = val
    mov %r9, %rbx      # rbx = x
    mov 40(%rbp), %r10 # r10 = y (return address at [rsp], then we pushed rbp=8, then 5 registers=40, so y is at rbp+8+40)
    
    xor %r8, %r8       # r8 = i (row counter)
    
.loop_rows:
    cmp %r8, %r12      # compare i with nrows
    jge .done          # if i >= nrows, exit
    
    # Get row bounds: rowptr[i] and rowptr[i+1]
    mov (%r13, %r8, 8), %r9    # r9 = rowptr[i]
    mov 8(%r13, %r8, 8), %rax  # rax = rowptr[i+1]
    
    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0
    
    # Check if row is empty (rowptr[i] >= rowptr[i+1])
    cmp %r9, %rax
    jle .store_result
    
    # r9 is already k = rowptr[i], rax = rowptr[i+1]
    mov %r9, %rcx      # rcx = k
    
.loop_elements:
    cmp %rcx, %rax     # compare k with rowptr[i+1]
    jge .store_result  # if k >= rowptr[i+1], done with this row
    
    # Load col[k]
    mov (%r14, %rcx, 8), %rsi   # rsi = col[k]
    
    # Load val[k] and x[col[k]]
    movsd (%r15, %rcx, 8), %xmm1 # xmm1 = val[k]
    movsd (%rbx, %rsi, 8), %xmm2  # xmm2 = x[col[k]]
    
    # Accumulate: s += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop_elements
    
.store_result:
    # y[i] = xmm0
    movsd %xmm0, (%r10, %r8, 8)
    
    inc %r8            # i++
    jmp .loop_rows
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
