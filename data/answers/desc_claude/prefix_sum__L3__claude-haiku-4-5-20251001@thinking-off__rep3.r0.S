.globl prefix_sum

prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Handle edge case: n <= 0
    cmp $0, %rdi
    jle .done
    
    # Initialize sum to 0
    xor %rax, %rax          # sum = 0
    xor %rcx, %rcx          # i = 0
    
.loop:
    # Load a[i]
    mov (%rsi, %rcx, 8), %r8
    
    # Add to running sum
    add %r8, %rax
    
    # Store sum to out[i]
    mov %rax, (%rdx, %rcx, 8)
    
    # Increment counter
    inc %rcx
    
    # Continue while i < n
    cmp %rcx, %rdi
    jg .loop
    
.done:
    ret
