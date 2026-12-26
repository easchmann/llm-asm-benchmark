.globl dot
dot:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return: xmm0 = dot product (double)
    
    xorpd %xmm0, %xmm0      # xmm0 = 0.0 (accumulator)
    
    mov %rdi, %rax
    shr $1, %rax            # rax = n / 2 (pairs of elements)
    
    cmp $0, %rax
    je remainder
    
    xor %rcx, %rcx          # rcx = 0 (pair counter)
    
pair_loop:
    cmp %rcx, %rax
    jle remainder
    
    # Load 2 doubles from x and y
    movupd (%rsi, %rcx, 16), %xmm1  # xmm1 = [x[2i], x[2i+1]]
    movupd (%rdx, %rcx, 16), %xmm2  # xmm2 = [y[2i], y[2i+1]]
    
    # Multiply and accumulate
    mulpd %xmm2, %xmm1              # xmm1 = [x[2i]*y[2i], x[2i+1]*y[2i+1]]
    addpd %xmm1, %xmm0              # xmm0 += xmm1
    
    inc %rcx
    jmp pair_loop
    
remainder:
    # Handle the last element if n is odd
    test $1, %rdi
    jz done
    
    # Index of last element is 2 * (n / 2) = n - 1 for odd n
    mov %rax, %rcx
    shl $1, %rcx
    
    movsd (%rsi, %rcx, 8), %xmm1    # xmm1 = x[n-1]
    movsd (%rdx, %rcx, 8), %xmm2    # xmm2 = y[n-1]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
done:
    # Horizontal add: sum the two 64-bit elements in xmm0
    movapd %xmm0, %xmm1
    psrldq $8, %xmm1                # Shift high element to low position
    addsd %xmm1, %xmm0              # xmm0[0] = xmm0[0] + xmm0[1]
    
    ret
