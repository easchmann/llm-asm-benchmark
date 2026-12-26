.globl mm2
mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Copy pointer arguments to callee-saved registers
    movq %r8, %r12          # tmp (7th arg, already in %r8)
    movq %r9, %r13          # A (8th arg, already in %r9)
    movq 40(%rsp), %r14     # B (9th arg, on stack)
    movq 48(%rsp), %rbx     # C (10th arg, on stack)
    movq 56(%rsp), %r11     # D (11th arg, on stack)
    
    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %xmm0 = alpha
    # %xmm1 = beta
    
    # First loop: tmp = alpha * A * B
    xorq %r8, %r8            # i = 0
.loop_i:
    cmpq %rdi, %r8
    jge .end_first_loop
    
    xorq %r9, %r9            # j = 0
.loop_j:
    cmpq %rsi, %r9
    jge .end_j
    
    xorpd %xmm2, %xmm2       # sum = 0.0
    
    xorq %r10, %r10          # k = 0
.loop_k_first:
    cmpq %rdx, %r10
    jge .end_k_first
    
    # Load A[i][k]
    movq %r8, %rax
    imulq %rdx, %rax
    addq %r10, %rax
    movsd (%r13,%rax,8), %xmm3
    
    # Load B[k][j]
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    movsd (%r14,%rax,8), %xmm4
    
    # Accumulate: sum += A[i][k] * B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r10
    jmp .loop_k_first
    
.end_k_first:
    # tmp[i][j] = alpha * sum
    mulsd %xmm0, %xmm2
    
    # Store to tmp[i][j]
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    movsd %xmm2, (%r12,%rax,8)
    
    incq %r9
    jmp .loop_j
    
.end_j:
    incq %r8
    jmp .loop_i
    
.end_first_loop:
    # Second loop: D = beta * D + tmp * C
    xorq %r8, %r8            # i = 0
.loop_i2:
    cmpq %rdi, %r8
    jge .end_second_loop
    
    xorq %r9, %r9            # l = 0
.loop_l:
    cmpq %rcx, %r9
    jge .end_l
    
    # Load D[i][l]
    movq %r8, %rax
    imulq %rcx, %rax
    addq %r9, %rax
    movsd (%r11,%rax,8), %xmm2
    
    # D[i][l] *= beta
    mulsd %xmm1, %xmm2
    
    # Compute sum_k(tmp[i][k] * C[k][l])
    xorpd %xmm4, %xmm4
    
    xorq %r10, %r10          # k = 0
.loop_k_second:
    cmpq %rsi, %r10
    jge .end_k_second
    
    # Load tmp[i][k]
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movsd (%r12,%rax,8), %xmm5
    
    # Load C[k][l]
    movq %r10, %rax
    imulq %rcx, %rax
    addq %r9, %rax
    movsd (%rbx,%rax,8), %xmm6
    
    # Accumulate: sum += tmp[i][k] * C[k][l]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %r10
    jmp .loop_k_second
    
.end_k_second:
    # D[i][l] = beta * D[i][l] + sum
    addsd %xmm4, %xmm2
    
    # Store to D[i][l]
    movq %r8, %rax
    imulq %rcx, %rax
    addq %r9, %rax
    movsd %xmm2, (%r11,%rax,8)
    
    incq %r9
    jmp .loop_l
    
.end_l:
    incq %r8
    jmp .loop_i2
    
.end_second_loop:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
