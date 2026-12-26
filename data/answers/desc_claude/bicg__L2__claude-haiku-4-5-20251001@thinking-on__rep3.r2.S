.globl bicg
.type bicg, @function
bicg:
    # Arguments (System V AMD64 ABI):
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # 8(%rsp) = r (before pushes, 24(%rsp) after two pushes)
    
    pushq %r12
    pushq %r13
    movq 24(%rsp), %r12  # %r12 = r pointer
    
    # Compute q = A * p
    xorq %r10, %r10      # %r10 = i (row index)
    
.q_loop_i:
    cmpq %rsi, %r10
    jge .q_done
    
    vxorpd %ymm0, %ymm0, %ymm0  # %ymm0 = accumulator for 4 doubles
    vxorpd %xmm3, %xmm3, %xmm3  # %xmm3 = accumulator for remainder
    
    # Calculate row offset: %rax = i*m
    movq %r10, %rax
    imulq %rdi, %rax
    
    xorq %r11, %r11      # %r11 = j (column index)
    
.q_loop_j:
    # Check if we have at least 4 elements left
    movq %rdi, %r13
    subq %r11, %r13      # %r13 = m - j
    cmpq $4, %r13
    jl .q_scalar_loop
    
    # Load 4 elements from A and p, multiply, and accumulate
    movq %rax, %r13
    addq %r11, %r13      # %r13 = i*m + j
    
    vmovupd (%rdx, %r13, 8), %ymm1
    vmovupd (%r9, %r11, 8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    addq $4, %r11
    jmp .q_loop_j
    
.q_scalar_loop:
    cmpq %rdi, %r11
    jge .q_end_j
    
    movq %rax, %r13
    addq %r11, %r13      # %r13 = i*m + j
    
    movsd (%rdx, %r13, 8), %xmm1
    mulsd (%r9, %r11, 8), %xmm1
    addsd %xmm1, %xmm3
    
    incq %r11
    jmp .q_scalar_loop
    
.q_end_j:
    # Horizontal sum of %ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0  # %xmm0 = [a+c, b+d]
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1       # %xmm1 = [b+d, b+d]
    addsd %xmm1, %xmm0          # %xmm0[0] = a+c+b+d
    
    # Add the remainder
    addsd %xmm3, %xmm0
    
    # Store q[i]
    movsd %xmm0, (%r8, %r10, 8)
    
    incq %r10
    jmp .q_loop_i
    
.q_done:
    # Compute s = A^T * r
    xorq %r10, %r10      # %r10 = j (column index)
    
.s_loop_j:
    cmpq %rdi, %r10
    jge .s_done
    
    vxorpd %xmm0, %xmm0, %xmm0  # %xmm0 = accumulator
    
    xorq %r11, %r11      # %r11 = i (row index)
    
.s_loop_i:
    cmpq %rsi, %r11
    jge .s_end_i
    
    # Calculate address of A[i*m + j]
    movq %r11, %rax
    imulq %rdi, %rax     # %rax = i*m
    addq %r10, %rax      # %rax = i*m + j
    
    movsd (%rdx, %rax, 8), %xmm1
    mulsd (%r12, %r11, 8), %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .s_loop_i
    
.s_end_i:
    # Store s[j]
    movsd %xmm0, (%rcx, %r10, 8)
    
    incq %r10
    jmp .s_loop_j
    
.s_done:
    popq %r13
    popq %r12
    ret
.size bicg, . - bicg
