.globl trmm
trmm:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A (base address)
    # rcx = B (base address)
    
    # Check if n or m is 0
    test %rdi, %rdi
    jz done
    test %rsi, %rsi
    jz done
    
    # Copy alpha to xmm1 for reuse
    movsd %xmm0, %xmm1
    
    xor %r8, %r8         # j = 0
loop_j:
    cmp %r8, %rsi
    jge done
    
    xor %r9, %r9         # i = 0
loop_i:
    cmp %r9, %rdi
    jge next_j
    
    # Load B[i,j]
    mov %r9, %r11
    imul %rsi, %r11
    add %r8, %r11       # r11 = i*n + j
    movsd (%rcx, %r11, 8), %xmm2
    
    # Multiply by alpha
    mulsd %xmm1, %xmm2
    
    # Compute sum of A[k,i] * B[k,j] for k in i+1..m-1
    xorpd %xmm3, %xmm3  # xmm3 = sum accumulator
    
    mov %r9, %r10       # k = i
    add $1, %r10        # k = i+1
loop_k:
    cmp %r10, %rdi
    jge sum_done
    
    # Load A[k,i]
    mov %r10, %r11
    imul %rdi, %r11
    add %r9, %r11       # r11 = k*m + i
    movsd (%rdx, %r11, 8), %xmm4
    
    # Load B[k,j]
    mov %r10, %r11
    imul %rsi, %r11
    add %r8, %r11       # r11 = k*n + j
    movsd (%rcx, %r11, 8), %xmm5
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    add $1, %r10
    jmp loop_k
    
sum_done:
    # Multiply sum by alpha
    mulsd %xmm1, %xmm3
    
    # Add to alpha * B[i,j]
    addsd %xmm3, %xmm2
    
    # Store result in B[i,j]
    mov %r9, %r11
    imul %rsi, %r11
    add %r8, %r11       # r11 = i*n + j
    movsd %xmm2, (%rcx, %r11, 8)
    
    add $1, %r9
    jmp loop_i
    
next_j:
    add $1, %r8
    jmp loop_j
    
done:
    ret
