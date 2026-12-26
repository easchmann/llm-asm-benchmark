.text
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
    
    xorq %r10, %r10           # i = 0
    
loop_i:
    cmpq %rdi, %r10
    jge end_all
    
    # Compute tmp[i] = alpha * dot_product(A[i,:], x)
    xorpd %xmm2, %xmm2       # sum_a = 0.0
    xorq %r11, %r11          # j = 0
    
loop_j_tmp:
    cmpq %rdi, %r11
    jge end_j_tmp
    
    # Compute linear index: i*n + j
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # Load A[i,j] and x[j]
    movsd (%rsi, %rax, 8), %xmm3    # A[i,j]
    movsd (%r8, %r11, 8), %xmm4     # x[j]
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r11
    jmp loop_j_tmp
    
end_j_tmp:
    # tmp[i] = alpha * sum_a
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rcx, %r10, 8)
    
    # Compute y[i] = tmp[i] + beta * dot_product(B[i,:], x)
    xorpd %xmm2, %xmm2       # sum_b = 0.0
    xorq %r11, %r11          # j = 0
    
loop_j_y:
    cmpq %rdi, %r11
    jge end_j_y
    
    # Compute linear index: i*n + j
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # Load B[i,j] and x[j]
    movsd (%rdx, %rax, 8), %xmm3    # B[i,j]
    movsd (%r8, %r11, 8), %xmm4     # x[j]
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r11
    jmp loop_j_y
    
end_j_y:
    # y[i] = tmp[i] + beta * sum_b
    mulsd %xmm1, %xmm2
    addsd (%rcx, %r10, 8), %xmm2
    movsd %xmm2, (%r9, %r10, 8)
    
    incq %r10
    jmp loop_i
    
end_all:
    ret
