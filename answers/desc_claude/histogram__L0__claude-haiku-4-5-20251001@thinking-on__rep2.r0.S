.globl histogram
histogram:
    # Arguments:
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins
    # rcx = hist pointer
    
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Save parameters in callee-saved registers
    movq %rdi, %r12      # r12 = n
    movq %rsi, %rbx      # rbx = data
    movq %rdx, %r13      # r13 = nbins
    movq %rcx, %r14      # r14 = hist
    
    # Clear histogram: hist[0..nbins-1] = 0
    xorq %rax, %rax      # rax = 0
    movq %r14, %rdi      # rdi = hist pointer (for rep stosq)
    movq %r13, %rcx      # rcx = nbins (for rep stosq)
    rep stosq            # Store 0 to hist[0..nbins-1]
    
    # Increment histogram: for each element in data, increment its bin
    xorq %r9, %r9        # r9 = i (loop counter)
    
.loop:
    cmpq %r12, %r9       # compare i with n
    jge .done            # if i >= n, exit loop
    
    movq (%rbx, %r9, 8), %rax    # rax = data[i]
    incq (%r14, %rax, 8)         # hist[data[i]]++
    
    incq %r9             # i++
    jmp .loop
    
.done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
