.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Load first element and store it to output
    mov (%rsi), %rax
    mov %rax, (%rdx)
    
    # If n == 1, we're done
    cmp $1, %rdi
    jle .done
    
    # Initialize loop counter to 1
    mov $1, %rcx
    
.loop:
    # Load a[i]
    mov (%rsi, %rcx, 8), %r8
    
    # Add to running prefix sum
    add %r8, %rax
    
    # Store result to out[i]
    mov %rax, (%rdx, %rcx, 8)
    
    # Increment counter
    inc %rcx
    
    # Continue looping while i < n
    cmp %rdi, %rcx
    jl .loop
    
.done:
    ret
