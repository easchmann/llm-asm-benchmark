.globl gesummv
.text
gesummv:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    testq %rdi, %rdi
    jle .Lreturn
    
    xorl %r10d, %r10d              # i = 0
    
.Lrow_loop:
    cmpq %rdi, %r10
    jge .Lreturn
    
    xorpd %xmm2, %xmm2            # sum_a = 0 (for tmp[i])
    xorpd %xmm3, %xmm3            # sum_b = 0 (for B sum)
    
    xorl %r11d, %r11d              # j = 0
    
.Lcol_loop:
    cmpq %rdi, %r11
    jge .Lcol_loop_end
    
    # Calculate index: i * n + j
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # Load A[i*n+j] and x[j]
    movsd (%rsi,%rax,8), %xmm4   # xmm4 = A[i*n+j]
    movsd (%r8,%r11,8), %xmm6    # xmm6 = x[j]
    
    # Compute A[i*n+j] * x[j] and accumulate
    mulsd %xmm6, %xmm4            # xmm4 = xmm4 * xmm6
    addsd %xmm4, %xmm2            # xmm2 = xmm2 + xmm4
    
    # Load B[i*n+j] and x[j]
    movsd (%rdx,%rax,8), %xmm5   # xmm5 = B[i*n+j]
    movsd (%r8,%r11,8), %xmm6    # xmm6 = x[j]
    
    # Compute B[i*n+j] * x[j] and accumulate
    mulsd %xmm6, %xmm5            # xmm5 = xmm5 * xmm6
    addsd %xmm5, %xmm3            # xmm3 = xmm3 + xmm5
    
    incq %r11
    jmp .Lcol_loop
    
.Lcol_loop_end:
    # Store tmp[i] = sum_a
    movsd %xmm2, (%rcx,%r10,8)
    
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm0, %xmm4            # xmm4 = alpha
    movsd %xmm2, %xmm6            # xmm6 = tmp[i]
    mulsd %xmm6, %xmm4            # xmm4 = xmm4 * xmm6
    
    movsd %xmm1, %xmm5            # xmm5 = beta
    movsd %xmm3, %xmm7            # xmm7 = sum_b
    mulsd %xmm7, %xmm5            # xmm5 = xmm5 * xmm7
    
    addsd %xmm5, %xmm4            # xmm4 = xmm4 + xmm5
    movsd %xmm4, (%r9,%r10,8)
    
    incq %r10
    jmp .Lrow_loop
    
.Lreturn:
    ret
