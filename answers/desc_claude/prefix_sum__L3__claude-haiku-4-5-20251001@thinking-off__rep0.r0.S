.globl prefix_sum
.text

prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Handle edge case: n <= 0 (though spec says n >= 1)
    cmp $0, %rdi
    jle .done
    
    # Initialize sum to 0
    xor %rax, %rax          # sum = 0
    xor %rcx, %rcx          # loop counter = 0
    
.loop:
    # Load a[i]
    mov (%rsi, %rcx, 8), %r8  # r8 = a[i]
    
    # Add to running sum
    add %r8, %rax           # sum += a[i]
    
    # Store sum to out[i]
    mov %rax, (%rdx, %rcx, 8)  # out[i] = sum
    
    # Increment counter
    inc %rcx
    
    # Check if we're done
    cmp %rcx, %rdi
    jg .loop
    
.done:
    ret
