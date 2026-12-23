.section .text
.globl histogram

histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to array of n longs)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to array of nbins longs)
    
    # First, initialize hist to all zeros
    # We need to zero out nbins long values (8 bytes each)
    
    movq %rdx, %rax        # rax = nbins
    xorq %r8, %r8          # r8 = 0 (for zeroing)
    
    # Zero out the histogram array
    testq %rax, %rax
    jz .done_init
    
    movq %rcx, %r9         # r9 = hist pointer
    xorq %r10, %r10        # r10 = counter
    
.zero_loop:
    cmpq %rax, %r10
    jge .done_init
    movq $0, (%r9,%r10,8)
    incq %r10
    jmp .zero_loop
    
.done_init:
    # Now process the data array
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    testq %rdi, %rdi
    jz .finish
    
    xorq %r10, %r10        # r10 = loop counter (i)
    
.count_loop:
    cmpq %rdi, %r10
    jge .finish
    
    # Load data[i]
    movq (%rsi,%r10,8), %rax
    
    # Increment hist[data[i]]
    incq (%rcx,%rax,8)
    
    incq %r10
    jmp .count_loop
    
.finish:
    ret
