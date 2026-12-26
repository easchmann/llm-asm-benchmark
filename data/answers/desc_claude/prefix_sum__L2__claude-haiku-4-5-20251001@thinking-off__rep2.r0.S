.globl prefix_sum
.p2align 4
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Handle n <= 0 (though spec says n >= 1)
    cmp $0, %rdi
    jle .done
    
    # Load first element: out[0] = a[0]
    mov (%rsi), %rax
    mov %rax, (%rdx)
    
    # If n == 1, we're done
    cmp $1, %rdi
    je .done
    
    # Initialize loop counter and accumulator
    mov $1, %rcx        # i = 1
    mov %rax, %r8       # accumulator = a[0]
    
.loop:
    # Load a[i]
    mov (%rsi,%rcx,8), %rax
    
    # Add to accumulator
    add %rax, %r8
    
    # Store to out[i]
    mov %r8, (%rdx,%rcx,8)
    
    # Increment counter
    inc %rcx
    
    # Continue if i < n
    cmp %rcx, %rdi
    jg .loop
    
.done:
    ret
