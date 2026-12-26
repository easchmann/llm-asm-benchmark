.globl dot
dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x pointer (const double *)
    #   rdx = y pointer (const double *)
    # Return: xmm0 (double)
    
    # Initialize accumulator to 0.0
    pxor %xmm0, %xmm0
    
    # Return 0 if n <= 0
    test %rdi, %rdi
    jle .done
    
    # Calculate number of 2-element pairs
    mov %rdi, %rax
    shr $1, %rax                   # rax = n / 2
    
    xor %rcx, %rcx                 # rcx = element index
    
    test %rax, %rax
    jz .remainder
    
    # Process 2 elements per iteration (2 doubles = 128 bits)
.loop:
    movupd (%rsi, %rcx, 8), %xmm1  # Load x[i], x[i+1]
    mulpd (%rdx, %rcx, 8), %xmm1   # Multiply by y[i], y[i+1]
    addpd %xmm1, %xmm0            # Add to accumulator
    
    add $2, %rcx                   # Move to next pair
    cmp %rcx, %rax
    jg .loop
    
    # Handle odd element if n is odd
.remainder:
    test $1, %rdi
    jz .done
    
    movsd (%rsi, %rcx, 8), %xmm1   # Load x[n-1]
    mulsd (%rdx, %rcx, 8), %xmm1   # Multiply by y[n-1]
    addsd %xmm1, %xmm0            # Add to accumulator
    
.done:
    ret
