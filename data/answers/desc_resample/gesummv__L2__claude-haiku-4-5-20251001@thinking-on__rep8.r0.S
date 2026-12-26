.section .text
.globl gesummv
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
    
    pushq %rbp
    movq %rsp, %rbp
    
    testq %rdi, %rdi
    jle .L_done
    
    # Phase 1: tmp = A * x
    xorq %r10, %r10
.L_phase1_row:
    cmpq %rdi, %r10
    jge .L_phase1_done
    
    xorpd %xmm2, %xmm2
    xorq %r11, %r11
.L_phase1_col:
    cmpq %rdi, %r11
    jge .L_phase1_col_done
    
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    movsd (%rsi,%rax,8), %xmm3
    movsd (%r8,%r11,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r11
    jmp .L_phase1_col
    
.L_phase1_col_done:
    movsd %xmm2, (%rcx,%r10,8)
    incq %r10
    jmp .L_phase1_row
    
.L_phase1_done:
    
    # Phase 2: y = alpha * tmp + beta * (B * x)
    xorq %r10, %r10
.L_phase2_row:
    cmpq %rdi, %r10
    jge .L_done
    
    xorpd %xmm2, %xmm2
    xorq %r11, %r11
.L_phase2_col:
    cmpq %rdi, %r11
    jge .L_phase2_col_done
    
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    movsd (%rdx,%rax,8), %xmm3
    movsd (%r8,%r11,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r11
    jmp .L_phase2_col
    
.L_phase2_col_done:
    movsd (%rcx,%r10,8), %xmm3
    mulsd %xmm0, %xmm3
    
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r9,%r10,8)
    
    incq %r10
    jmp .L_phase2_row
    
.L_done:
    popq %rbp
    ret
