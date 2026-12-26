.globl prefix_sum
.text
prefix_sum:
    # Arguments (System V x86-64 ABI):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    # Handle n <= 0 (though spec says n >= 1)
    test    %rdi, %rdi
    jle     .Ldone
    
    # Initialize accumulator (running sum)
    xor     %rax, %rax          # rax = 0 (accumulator for running sum)
    xor     %rcx, %rcx          # rcx = loop counter (i = 0)
    
.Lloop:
    # Load a[i]
    mov     (%rsi, %rcx, 8), %r8
    
    # Add to accumulator: rax += a[i]
    add     %r8, %rax
    
    # Store accumulator to out[i]
    mov     %rax, (%rdx, %rcx, 8)
    
    # Increment counter
    inc     %rcx
    
    # Check if we've processed all elements
    cmp     %rcx, %rdi
    jg      .Lloop
    
.Ldone:
    ret
