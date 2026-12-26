.globl atax
atax:
    # m = rdi, n = rsi, A = rdx, x = rcx, y = r8, tmp = r9
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    
    # Step 1: tmp = A x
    xorq %r10, %r10        # i = 0 (loop over m)
.L1_loop_i:
    cmpq %rdi, %r10        # if i >= m, break
    jge .L1_done
    
    xorpd %xmm0, %xmm0    # accumulator = 0.0
    xorq %r11, %r11        # j = 0 (loop over n)
    
.L1_loop_j:
    cmpq %rsi, %r11        # if j >= n, break
    jge .L1_sum_done
    
    # Compute index i*n + j
    movq %r10, %r12        # r12 = i
    imulq %rsi, %r12       # r12 = i*n
    addq %r11, %r12        # r12 = i*n + j
    
    movsd (%rdx, %r12, 8), %xmm1  # load A[i*n + j]
    movsd (%rcx, %r11, 8), %xmm2  # load x[j]
    mulsd %xmm2, %xmm1    # A[i*n + j] * x[j]
    addsd %xmm1, %xmm0    # accumulator += A[i*n + j] * x[j]
    
    incq %r11
    jmp .L1_loop_j
    
.L1_sum_done:
    movsd %xmm0, (%r9, %r10, 8)  # tmp[i] = accumulator
    incq %r10
    jmp .L1_loop_i
    
.L1_done:
    # Step 2: y = A^T tmp
    xorq %r10, %r10        # j = 0 (loop over n)
    
.L2_loop_j:
    cmpq %rsi, %r10        # if j >= n, break
    jge .L2_done
    
    xorpd %xmm0, %xmm0    # accumulator = 0.0
    xorq %r11, %r11        # i = 0 (loop over m)
    
.L2_loop_i:
    cmpq %rdi, %r11        # if i >= m, break
    jge .L2_sum_done
    
    # Compute index i*n + j
    movq %r11, %r12        # r12 = i
    imulq %rsi, %r12       # r12 = i*n
    addq %r10, %r12        # r12 = i*n + j
    
    movsd (%rdx, %r12, 8), %xmm1  # load A[i*n + j]
    movsd (%r9, %r11, 8), %xmm2   # load tmp[i]
    mulsd %xmm2, %xmm1    # A[i*n + j] * tmp[i]
    addsd %xmm1, %xmm0    # accumulator += A[i*n + j] * tmp[i]
    
    incq %r11
    jmp .L2_loop_i
    
.L2_sum_done:
    movsd %xmm0, (%r8, %r10, 8)  # y[j] = accumulator
    incq %r10
    jmp .L2_loop_j
    
.L2_done:
    popq %r12
    popq %rbp
    ret
