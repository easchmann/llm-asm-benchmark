.globl bicg

bicg:
    # Arguments (System V AMD64 ABI):
    # %rdi = m (long)
    # %rsi = n (long)
    # %rdx = A (const double*)
    # %rcx = s (double*)
    # %r8 = q (double*)
    # %r9 = p (const double*)
    # 8(%rsp) = r (const double*)
    
    # Save callee-saved register r12
    pushq %r12
    
    # Load r pointer from stack
    # Original offset was 8(%rsp), after push it's 16(%rsp)
    movq 16(%rsp), %r10
    
    # Initialize s[0..m-1] = 0.0
    xorpd %xmm0, %xmm0  # xmm0 = 0.0
    xorq %rax, %rax     # rax = 0 (loop counter)
    
.init_s_loop:
    cmpq %rdi, %rax
    jge .init_s_done
    movsd %xmm0, (%rcx, %rax, 8)
    addq $1, %rax
    jmp .init_s_loop
    
.init_s_done:
    # Main loop: for i = 0 to n-1
    xorq %r11, %r11  # r11 = i = 0
    
.loop_i:
    cmpq %rsi, %r11
    jge .done
    
    # Initialize q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8, %r11, 8)
    
    # Inner loop: for j = 0 to m-1
    xorq %r12, %r12  # r12 = j = 0
    
    # Calculate pointer to A[i*m]
    movq %r11, %rax
    imulq %rdi, %rax
    leaq (%rdx, %rax, 8), %rax  # rax = &A[i*m]
    
    # Load r[i] into xmm1
    movsd (%r10, %r11, 8), %xmm1
    
.loop_j:
    cmpq %rdi, %r12
    jge .loop_j_done
    
    # Load A[i*m + j]
    movsd (%rax, %r12, 8), %xmm2
    
    # Update s[j] += r[i] * A[i*m + j]
    movsd (%rcx, %r12, 8), %xmm3  # xmm3 = s[j]
    movsd %xmm1, %xmm4            # xmm4 = r[i]
    mulsd %xmm2, %xmm4            # xmm4 = r[i] * A[i*m + j]
    addsd %xmm4, %xmm3            # xmm3 = s[j] + r[i] * A[i*m + j]
    movsd %xmm3, (%rcx, %r12, 8)
    
    # Update q[i] += A[i*m + j] * p[j]
    movsd (%r9, %r12, 8), %xmm3   # xmm3 = p[j]
    movsd (%r8, %r11, 8), %xmm4   # xmm4 = q[i]
    mulsd %xmm3, %xmm2            # xmm2 = A[i*m + j] * p[j]
    addsd %xmm2, %xmm4            # xmm4 = q[i] + A[i*m + j] * p[j]
    movsd %xmm4, (%r8, %r11, 8)
    
    addq $1, %r12
    jmp .loop_j
    
.loop_j_done:
    addq $1, %r11
    jmp .loop_i
    
.done:
    popq %r12
    ret
