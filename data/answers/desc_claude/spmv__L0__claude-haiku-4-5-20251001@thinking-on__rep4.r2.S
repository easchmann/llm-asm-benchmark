.globl spmv
spmv:
    # Arguments in System V x86-64 calling convention:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # 8(%rsp) = y (before any pushes)
    
    pushq %r12                      # save r12
    pushq %r13                      # save r13
    
    xorq %rax, %rax                 # i = 0
    testq %rdi, %rdi                # check if nrows <= 0
    jle .done
    
    movq 24(%rsp), %r10             # r10 = y pointer
    
.outer_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx, %rax, 8), %r11      # r11 = rowptr[i]
    movq 8(%rdx, %rax, 8), %r12     # r12 = rowptr[i+1]
    
    # Initialize accumulator s = 0.0
    xorpd %xmm0, %xmm0
    
    # Check if row is empty
    cmpq %r12, %r11
    jge .store_result
    
.inner_loop:
    # Load col[k]
    movq (%rcx, %r11, 8), %r13
    
    # Load val[k] and x[col[k]]
    movsd (%r8, %r11, 8), %xmm1     # xmm1 = val[k]
    movsd (%r9, %r13, 8), %xmm2     # xmm2 = x[col[k]]
    
    # Accumulate: s += val[k] * x[col[k]]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    # Increment k and check loop condition
    incq %r11
    cmpq %r12, %r11
    jl .inner_loop
    
.store_result:
    # Store s in y[i]
    movsd %xmm0, (%r10, %rax, 8)
    
    # Increment i and check loop condition
    incq %rax
    cmpq %rdi, %rax
    jl .outer_loop
    
.done:
    popq %r13                       # restore r13
    popq %r12                       # restore r12
    ret
