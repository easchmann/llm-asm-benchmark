.globl bicg
bicg:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # r pointer is at [rsp+8] (7th argument on stack)
    
    movq 8(%rsp), %rax   # rax = r pointer
    xorq %r11, %r11      # r11 = 0 (j counter for s computation)
    
    # Compute s = A^T * r
    # s[j] = sum_i A[i*m + j] * r[i]
.s_j_loop:
    cmpq %rdi, %r11      # j < m?
    jge .compute_q
    
    pxor %xmm0, %xmm0    # xmm0 = accumulator for s[j]
    xorq %r10, %r10      # r10 = 0 (i counter)
    
.s_i_loop:
    cmpq %rsi, %r10      # i < n?
    jge .s_j_next
    
    # Calculate A[i*m + j] address
    movq %r10, %r12
    imulq %rdi, %r12     # r12 = i*m
    addq %r11, %r12      # r12 = i*m + j
    
    # s[j] += A[i*m + j] * r[i]
    movsd (%rdx, %r12, 8), %xmm1   # xmm1 = A[i*m + j]
    movsd (%rax, %r10, 8), %xmm2   # xmm2 = r[i]
    mulsd %xmm2, %xmm1              # xmm1 *= xmm2
    addsd %xmm1, %xmm0              # xmm0 += xmm1
    
    addq $1, %r10
    jmp .s_i_loop
    
.s_j_next:
    movsd %xmm0, (%rcx, %r11, 8)   # s[j] = xmm0
    addq $1, %r11
    jmp .s_j_loop
    
    # Compute q = A * p
    # q[i] = sum_j A[i*m + j] * p[j]
.compute_q:
    xorq %r10, %r10      # r10 = 0 (i counter)
    
.q_i_loop:
    cmpq %rsi, %r10      # i < n?
    jge .return
    
    pxor %xmm0, %xmm0    # xmm0 = accumulator for q[i]
    xorq %r11, %r11      # r11 = 0 (j counter)
    
.q_j_loop:
    cmpq %rdi, %r11      # j < m?
    jge .q_i_next
    
    # Calculate A[i*m + j] address
    movq %r10, %r12
    imulq %rdi, %r12     # r12 = i*m
    addq %r11, %r12      # r12 = i*m + j
    
    # q[i] += A[i*m + j] * p[j]
    movsd (%rdx, %r12, 8), %xmm1   # xmm1 = A[i*m + j]
    movsd (%r9, %r11, 8), %xmm2    # xmm2 = p[j]
    mulsd %xmm2, %xmm1              # xmm1 *= xmm2
    addsd %xmm1, %xmm0              # xmm0 += xmm1
    
    addq $1, %r11
    jmp .q_j_loop
    
.q_i_next:
    movsd %xmm0, (%r8, %r10, 8)    # q[i] = xmm0
    addq $1, %r10
    jmp .q_i_loop
    
.return:
    ret
