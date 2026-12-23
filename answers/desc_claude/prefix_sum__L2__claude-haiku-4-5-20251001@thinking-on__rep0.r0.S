.globl prefix_sum
prefix_sum:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array of long)
    # rdx = out (pointer to output array of long)
    
    xorq %rax, %rax     # rax = sum = 0
    xorq %rcx, %rcx     # rcx = i = 0
    
.loop:
    # Load a[i]
    movq (%rsi, %rcx, 8), %r8
    
    # Add a[i] to running sum
    addq %r8, %rax
    
    # Store sum to out[i]
    movq %rax, (%rdx, %rcx, 8)
    
    # Increment loop counter
    incq %rcx
    
    # Check if i < n, continue if true
    cmpq %rdi, %rcx
    jl .loop
    
    ret
