.globl prefix_sum

prefix_sum:
    # System V AMD64 calling convention:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Check if n <= 0
    testq %rdi, %rdi
    jle .done
    
    # Initialize running sum to 0
    xorq %rax, %rax
    
    # Initialize loop counter to 0
    xorq %rcx, %rcx
    
.loop:
    # Load a[i] into r8
    movq (%rsi,%rcx,8), %r8
    
    # Add to running sum: sum += a[i]
    addq %r8, %rax
    
    # Store sum to out[i]
    movq %rax, (%rdx,%rcx,8)
    
    # Increment loop counter
    incq %rcx
    
    # Continue while i < n
    cmpq %rdi, %rcx
    jl .loop
    
.done:
    ret
