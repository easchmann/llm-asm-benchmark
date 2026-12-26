.globl dot
dot:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return: xmm0 = dot product (double)
    
    xorpd %xmm0, %xmm0      # xmm0 = 0.0 (accumulator)
    
    xor %rcx, %rcx          # rcx = 0 (element index)
    
    # Process pairs of elements (16 bytes = 2 doubles)
loop:
    mov %rdi, %rax
    sub %rcx, %rax          # rax = n - rcx (remaining elements)
    
    cmp $1, %rax            # if remaining <= 1, go to remainder
    jle remainder
    
    # Load 2 doubles from x and y
    movupd (%rsi, %rcx, 8), %xmm1   # xmm1 = [x[rcx], x[rcx+1]]
    movupd (%rdx, %rcx, 8), %xmm2   # xmm2 = [y[rcx], y[rcx+1]]
    
    # Multiply and accumulate
    mulpd %xmm2, %xmm1              # xmm1 = [x[rcx]*y[rcx], x[rcx+1]*y[rcx+1]]
    addpd %xmm1, %xmm0              # xmm0 += xmm1
    
    add $2, %rcx                     # rcx += 2 (process next pair)
    jmp loop
    
remainder:
    cmp %rcx, %rdi          # if rcx >= n, we're done
    jle done
    
    # Load and process last element
    movsd (%rsi, %rcx, 8), %xmm1    # xmm1 = x[rcx]
    movsd (%rdx, %rcx, 8), %xmm2    # xmm2 = y[rcx]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
done:
    # Horizontal add: sum the two 64-bit elements in xmm0
    movapd %xmm0, %xmm1
    psrldq $8, %xmm1                # Shift high element to low position
    addsd %xmm1, %xmm0              # xmm0[0] = xmm0[0] + xmm0[1]
    
    ret
