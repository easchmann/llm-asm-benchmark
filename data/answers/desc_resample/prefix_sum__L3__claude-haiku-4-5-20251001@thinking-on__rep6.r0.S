.globl prefix_sum

prefix_sum:
    # Arguments (System V AMD64 ABI):
    # %rdi = n (number of elements)
    # %rsi = a (input array pointer)
    # %rdx = out (output array pointer)
    
    # Check if n > 0
    test %rdi, %rdi
    jle .done
    
    # Load first element: out[0] = a[0]
    movq (%rsi), %rax
    movq %rax, (%rdx)
    
    # If n == 1, we're done
    cmpq $1, %rdi
    je .done
    
    # Initialize loop counter to 1
    movq $1, %rcx
    
.loop:
    # Load a[i] where i = rcx
    movq (%rsi,%rcx,8), %r8
    
    # Add to running sum
    addq %r8, %rax
    
    # Store result to out[i]
    movq %rax, (%rdx,%rcx,8)
    
    # Increment counter
    incq %rcx
    
    # Check loop condition: if rcx < rdi, continue
    cmpq %rdi, %rcx
    jl .loop
    
.done:
    ret
