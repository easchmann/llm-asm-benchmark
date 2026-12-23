.globl dot

dot:
    # rdi = n (long) - number of elements
    # rsi = x (const double *) - pointer to x array
    # rdx = y (const double *) - pointer to y array
    # Return: xmm0 (double) - dot product result
    
    test %rdi, %rdi
    jle .zero
    
    # Initialize accumulator
    xorpd %xmm0, %xmm0
    xor %rax, %rax             # index = 0
    
    # Process pairs of elements using packed operations
    mov %rdi, %rcx
    shr $1, %rcx               # rcx = n / 2
    
    test %rcx, %rcx
    jz .remainder_check
    
.pair_loop:
    # Load two consecutive doubles from x and y
    movupd (%rsi, %rax, 8), %xmm1    # xmm1 = [x[i+1], x[i]]
    movupd (%rdx, %rax, 8), %xmm2    # xmm2 = [y[i+1], y[i]]
    
    # Multiply element-wise
    mulpd %xmm2, %xmm1               # xmm1 = [x[i+1]*y[i+1], x[i]*y[i]]
    
    # Add to accumulator
    addpd %xmm1, %xmm0
    
    add $2, %rax
    dec %rcx
    jnz .pair_loop
    
.remainder_check:
    # Sum the two 64-bit values in xmm0
    # xmm0 = [sum_high, sum_low]
    movsd %xmm0, %xmm1         # xmm1[0] = sum_low
    psrldq $8, %xmm0           # xmm0 = [0, sum_high]
    addsd %xmm1, %xmm0         # xmm0[0] = sum_low + sum_high
    
    # Check if n is odd
    test $1, %rdi
    jz .done
    
.last_element:
    # Process the final element if n is odd
    movsd (%rsi, %rax, 8), %xmm1
    mulsd (%rdx, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
.done:
    ret
    
.zero:
    xorpd %xmm0, %xmm0
    ret
