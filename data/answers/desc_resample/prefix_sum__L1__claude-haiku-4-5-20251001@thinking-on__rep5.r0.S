.globl prefix_sum
prefix_sum:
    # Arguments (System V AMD64 ABI):
    # %rdi = n (number of elements, at least 1)
    # %rsi = a (const long *a, input array)
    # %rdx = out (long *out, output array)
    
    xorq %rax, %rax     # %rax = accumulator, initialized to 0
    xorq %rcx, %rcx     # %rcx = loop counter / index
    
.loop:
    cmpq %rdi, %rcx     # compare index with n
    jge .done           # exit if index >= n
    
    # Accumulate: accumulator += a[index]
    addq (%rsi,%rcx,8), %rax
    
    # Store: out[index] = accumulator
    movq %rax, (%rdx,%rcx,8)
    
    # Increment loop counter
    incq %rcx
    jmp .loop
    
.done:
    ret
