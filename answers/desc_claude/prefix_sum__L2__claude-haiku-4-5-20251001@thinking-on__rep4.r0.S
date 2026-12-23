.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xor %rax, %rax          # rax = accumulator (running sum)
    xor %rcx, %rcx          # rcx = loop counter (i)
    
.loop:
    # Load a[i] into r8
    mov (%rsi, %rcx, 8), %r8
    
    # Add to accumulator
    add %r8, %rax
    
    # Store result to out[i]
    mov %rax, (%rdx, %rcx, 8)
    
    # Increment loop counter
    inc %rcx
    
    # Check if i < n, continue looping if so
    cmp %rcx, %rdi
    jg .loop
    
    ret
