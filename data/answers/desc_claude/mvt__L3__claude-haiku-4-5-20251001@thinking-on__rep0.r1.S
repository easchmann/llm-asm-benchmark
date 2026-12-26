.globl mvt
mvt:
    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = x1 (double *)
    # %rdx = x2 (double *)
    # %rcx = y_1 (const double *)
    # %r8 = y_2 (const double *)
    # %r9 = A (const double *)
    
    # First loop: x1 += A * y_1
    xorq %r10, %r10        # i = 0
    
.L_loop1_i:
    cmpq %rdi, %r10
    jge .L_loop1_done
    
    movsd (%rsi, %r10, 8), %xmm0   # xmm0 = x1[i]
    xorpd %xmm1, %xmm1             # xmm1 = 0 (accumulator)
    xorq %r11, %r11                # j = 0
    
    # Calculate pointer to A[i*n]
    movq %r10, %rax
    imulq %rdi, %rax
    leaq (%r9, %rax, 8), %rax
    
.L_loop1_j:
    cmpq %rdi, %r11
    jge .L_loop1_j_done
    
    # Load and compute A[i*n + j] * y_1[j]
    movsd (%rax, %r11, 8), %xmm2   # xmm2 = A[i*n + j]
    movsd (%rcx, %r11, 8), %xmm3   # xmm3 = y_1[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r11
    jmp .L_loop1_j
    
.L_loop1_j_done:
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %r10, 8)
    
    incq %r10
    jmp .L_loop1_i
    
.L_loop1_done:
    
    # Second loop: x2 += A^T * y_2
    xorq %r10, %r10        # i = 0
    
.L_loop2_i:
    cmpq %rdi, %r10
    jge .L_loop2_done
    
    movsd (%rdx, %r10, 8), %xmm0    # xmm0 = x2[i]
    xorpd %xmm1, %xmm1              # xmm1 = 0 (accumulator)
    xorq %r11, %r11                 # j = 0
    
.L_loop2_j:
    cmpq %rdi, %r11
    jge .L_loop2_j_done
    
    # A^T[i, j] = A[j, i] = A[j*n + i]
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r10, %rax
    
    movsd (%r9, %rax, 8), %xmm2     # xmm2 = A[j*n + i]
    movsd (%r8, %r11, 8), %xmm3     # xmm3 = y_2[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r11
    jmp .L_loop2_j
    
.L_loop2_j_done:
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx, %r10, 8)
    
    incq %r10
    jmp .L_loop2_i
    
.L_loop2_done:
    
    ret
