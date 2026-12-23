.globl gesummv

gesummv:
    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A (pointer)
    # %rdx = B (pointer)
    # %rcx = tmp (pointer)
    # %r8 = x (pointer)
    # %r9 = y (pointer)
    
    pushq %r12
    
    cmpq $0, %rdi
    jle .done
    
    xorq %r10, %r10        # i = 0
    
.loop_i:
    cmpq %rdi, %r10
    jge .done
    
    # Calculate row base: i * n (in element units)
    movq %r10, %rax
    imulq %rdi, %rax
    
    # ===== tmp[i] = sum_j A[i][j] * x[j] =====
    xorpd %xmm7, %xmm7    # sum accumulator
    xorq %r11, %r11        # j = 0
    
    # Precompute address of A[i*n]
    leaq (%rsi, %rax, 8), %r12
    
.sum_A:
    cmpq %rdi, %r11
    jge .sum_A_done
    
    # Load A[i*n + j]
    movsd (%r12, %r11, 8), %xmm2
    
    # Load x[j]
    movsd (%r8, %r11, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm7
    
    incq %r11
    jmp .sum_A
    
.sum_A_done:
    # Store tmp[i]
    movsd %xmm7, (%rcx, %r10, 8)
    
    # ===== y[i] = sum_j B[i][j] * x[j] =====
    xorpd %xmm7, %xmm7    # sum accumulator
    xorq %r11, %r11        # j = 0
    
    # Precompute address of B[i*n]
    leaq (%rdx, %rax, 8), %r12
    
.sum_B:
    cmpq %rdi, %r11
    jge .sum_B_done
    
    # Load B[i*n + j]
    movsd (%r12, %r11, 8), %xmm2
    
    # Load x[j]
    movsd (%r8, %r11, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm7
    
    incq %r11
    jmp .sum_B
    
.sum_B_done:
    # Now xmm7 = sum_j B[i][j] * x[j]
    
    # Load tmp[i]
    movsd (%rcx, %r10, 8), %xmm2
    
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    mulsd %xmm0, %xmm2    # xmm2 = alpha * tmp[i]
    mulsd %xmm1, %xmm7    # xmm7 = beta * (sum B[i][j] * x[j])
    addsd %xmm7, %xmm2    # xmm2 = alpha * tmp[i] + beta * y[i]
    
    # Store y[i]
    movsd %xmm2, (%r9, %r10, 8)
    
    # Next iteration
    incq %r10
    jmp .loop_i
    
.done:
    popq %r12
    ret
