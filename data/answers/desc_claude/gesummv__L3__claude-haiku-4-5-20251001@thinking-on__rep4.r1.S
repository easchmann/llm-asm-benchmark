.text
.globl gesummv
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    
    # Phase 1: compute tmp = A * x
    xorq %rax, %rax
    
.phase1_i:
    cmpq %rdi, %rax
    jge .phase1_end
    
    xorpd %xmm2, %xmm2
    xorq %r10, %r10
    
.phase1_j:
    cmpq %rdi, %r10
    jge .phase1_j_end
    
    movq %rax, %r11
    imulq %rdi, %r11
    addq %r10, %r11
    
    movsd (%rsi, %r11, 8), %xmm3
    mulsd (%r8, %r10, 8), %xmm3
    addsd %xmm3, %xmm2
    
    incq %r10
    jmp .phase1_j
    
.phase1_j_end:
    movsd %xmm2, (%rcx, %rax, 8)
    incq %rax
    jmp .phase1_i
    
.phase1_end:
    # Phase 2: compute y = alpha * tmp + beta * (B * x)
    xorq %rax, %rax
    
.phase2_i:
    cmpq %rdi, %rax
    jge .done
    
    xorpd %xmm2, %xmm2
    xorq %r10, %r10
    
.phase2_j:
    cmpq %rdi, %r10
    jge .phase2_j_end
    
    movq %rax, %r11
    imulq %rdi, %r11
    addq %r10, %r11
    
    movsd (%rdx, %r11, 8), %xmm3
    mulsd (%r8, %r10, 8), %xmm3
    addsd %xmm3, %xmm2
    
    incq %r10
    jmp .phase2_j
    
.phase2_j_end:
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r9, %rax, 8)
    
    incq %rax
    jmp .phase2_i
    
.done:
    ret
