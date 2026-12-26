.globl gesummv
gesummv:
    pushq %rbp
    movq %rsp, %rbp
    
    # Compute tmp = A * x
    xorq %r10, %r10              # i = 0
.loop_i_tmp:
    cmpq %rdi, %r10
    jge .done_tmp
    
    pxor %xmm2, %xmm2            # accumulator = 0
    
    xorq %r11, %r11              # j = 0
.loop_j_tmp:
    cmpq %rdi, %r11
    jge .done_j_tmp
    
    movq %r10, %r12
    imulq %rdi, %r12             # r12 = i*n
    addq %r11, %r12              # r12 = i*n + j
    
    movsd (%rsi,%r12,8), %xmm3   # xmm3 = A[i*n + j]
    movsd (%r8,%r11,8), %xmm4    # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r11
    jmp .loop_j_tmp
    
.done_j_tmp:
    movsd %xmm2, (%rcx,%r10,8)   # tmp[i] = accumulator
    
    incq %r10
    jmp .loop_i_tmp
    
.done_tmp:
    # Compute y = alpha * tmp + beta * B * x
    xorq %r10, %r10              # i = 0
.loop_i_y:
    cmpq %rdi, %r10
    jge .done_y
    
    pxor %xmm2, %xmm2            # accumulator = 0
    
    xorq %r11, %r11              # j = 0
.loop_j_y:
    cmpq %rdi, %r11
    jge .done_j_y
    
    movq %r10, %r12
    imulq %rdi, %r12             # r12 = i*n
    addq %r11, %r12              # r12 = i*n + j
    
    movsd (%rdx,%r12,8), %xmm3   # xmm3 = B[i*n + j]
    movsd (%r8,%r11,8), %xmm4    # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r11
    jmp .loop_j_y
    
.done_j_y:
    movsd (%rcx,%r10,8), %xmm3   # xmm3 = tmp[i]
    mulsd %xmm0, %xmm3           # xmm3 = alpha * tmp[i]
    
    mulsd %xmm1, %xmm2           # xmm2 = beta * (B*x)[i]
    addsd %xmm2, %xmm3           # xmm3 += xmm2
    
    movsd %xmm3, (%r9,%r10,8)    # y[i] = result
    
    incq %r10
    jmp .loop_i_y
    
.done_y:
    leave
    ret
