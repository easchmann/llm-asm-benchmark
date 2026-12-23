.globl gesummv
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    test %rdi, %rdi
    jle .end
    
    xor %r10, %r10              # i = 0
    
.loop_i:
    cmp %r10, %rdi
    jge .end
    
    xorpd %xmm2, %xmm2          # tmp_sum = 0.0
    xorpd %xmm3, %xmm3          # y_sum = 0.0
    
    mov %r10, %r12
    imul %rdi, %r12             # r12 = i*n
    
    xor %r11, %r11              # j = 0
    
.loop_j:
    cmp %r11, %rdi
    jge .end_j
    
    mov %r12, %rax
    add %r11, %rax              # rax = i*n + j
    
    movsd (%rsi,%rax,8), %xmm4  # xmm4 = A[i*n+j]
    movsd (%rdx,%rax,8), %xmm5  # xmm5 = B[i*n+j]
    movsd (%r8,%r11,8), %xmm6   # xmm6 = x[j]
    
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm2          # tmp_sum += A[i*n+j] * x[j]
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3          # y_sum += B[i*n+j] * x[j]
    
    inc %r11
    jmp .loop_j
    
.end_j:
    mov %r10, %rax
    movsd %xmm2, (%rcx,%rax,8)  # tmp[i] = tmp_sum
    
    mulsd %xmm0, %xmm2          # xmm2 = alpha * tmp_sum
    mulsd %xmm1, %xmm3          # xmm3 = beta * y_sum
    addsd %xmm3, %xmm2          # xmm2 = alpha * tmp_sum + beta * y_sum
    
    movsd %xmm2, (%r9,%rax,8)   # y[i] = alpha * tmp_sum + beta * y_sum
    
    inc %r10
    jmp .loop_i
    
.end:
    ret
