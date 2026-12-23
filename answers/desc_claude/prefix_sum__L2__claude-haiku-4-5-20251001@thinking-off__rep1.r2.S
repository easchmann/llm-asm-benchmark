.globl prefix_sum

prefix_sum:
    # rdi = n
    # rsi = a (input array)
    # rdx = out (output array)
    
    # Handle edge case: n = 0 (though problem says n >= 1)
    cmpq $0, %rdi
    je .L_end
    
    # Initialize: out[0] = a[0]
    movq (%rsi), %rax
    movq %rax, (%rdx)
    
    # If n = 1, we're done
    cmpq $1, %rdi
    je .L_end
    
    # rax will hold the running sum
    # rdi = n
    # rsi = a
    # rdx = out
    # rcx = loop counter (starting from 1)
    
    movq $1, %rcx
    
.L_loop:
    # Load a[rcx]
    movq (%rsi, %rcx, 8), %r8
    
    # Add to running sum
    addq %r8, %rax
    
    # Store to out[rcx]
    movq %rax, (%rdx, %rcx, 8)
    
    # Increment counter
    incq %rcx
    
    # Check if done
    cmpq %rcx, %rdi
    jg .L_loop
    
.L_end:
    ret
