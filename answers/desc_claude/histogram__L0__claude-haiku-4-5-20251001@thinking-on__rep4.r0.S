.globl histogram

histogram:
    # Arguments: rdi=n, rsi=data, rdx=nbins, rcx=hist
    
    pushq %r12
    pushq %r13
    
    movq %rdx, %r12        # r12 = nbins
    movq %rcx, %r13        # r13 = hist
    
    # Zero out hist[0..nbins-1]
    xorq %r8, %r8          # r8 = i = 0
    
.L_zero_loop:
    movq $0, (%r13, %r8, 8)    # hist[i] = 0
    incq %r8                   # i++
    cmpq %r12, %r8             # compare i with nbins
    jl .L_zero_loop            # if i < nbins, loop
    
    # Count occurrences in data
    xorq %r8, %r8          # r8 = i = 0
    
.L_hist_loop:
    movq (%rsi, %r8, 8), %r10  # r10 = data[i]
    addq $1, (%r13, %r10, 8)   # hist[data[i]]++
    incq %r8                   # i++
    cmpq %rdi, %r8             # compare i with n
    jl .L_hist_loop            # if i < n, loop
    
    popq %r13
    popq %r12
    ret
