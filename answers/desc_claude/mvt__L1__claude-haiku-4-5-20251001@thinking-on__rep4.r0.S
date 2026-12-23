.globl mvt
.p2align 4
mvt:
    # Arguments:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    
    # First part: x1[i] += sum_j(A[i*n + j] * y_1[j])
    xorq %r10, %r10         # i = 0
    
.L1_loop_i:
    cmpq %rdi, %r10
    jge .L1_done
    
    xorpd %xmm0, %xmm0     # sum = 0.0
    xorq %r11, %r11         # j = 0
    
.L1_loop_j:
    cmpq %rdi, %r11
    jge .L1_j_done
    
    movq %r10, %rax
    imulq %rdi, %rax        # rax = i*n
    addq %r11, %rax         # rax = i*n + j
    
    movsd (%r9, %rax, 8), %xmm1    # A[i*n + j]
    mulsd (%rcx, %r11, 8), %xmm1   # * y_1[j]
    addsd %xmm1, %xmm0             # sum += ...
    
    incq %r11
    jmp .L1_loop_j
    
.L1_j_done:
    addsd (%rsi, %r10, 8), %xmm0   # sum += x1[i]
    movsd %xmm0, (%rsi, %r10, 8)   # x1[i] = sum
    
    incq %r10
    jmp .L1_loop_i
    
.L1_done:
    # Second part: x2[i] += sum_j(A[j*n + i] * y_2[j])
    xorq %r10, %r10         # i = 0
    
.L2_loop_i:
    cmpq %rdi, %r10
    jge .L2_done
    
    xorpd %xmm0, %xmm0     # sum = 0.0
    xorq %r11, %r11         # j = 0
    
.L2_loop_j:
    cmpq %rdi, %r11
    jge .L2_j_done
    
    movq %r11, %rax
    imulq %rdi, %rax        # rax = j*n
    addq %r10, %rax         # rax = j*n + i
    
    movsd (%r9, %rax, 8), %xmm1           # A[j*n + i]
    mulsd (%r8, %r11, 8), %xmm1           # * y_2[j]
    addsd %xmm1, %xmm0                    # sum += ...
    
    incq %r11
    jmp .L2_loop_j
    
.L2_j_done:
    addsd (%rdx, %r10, 8), %xmm0   # sum += x2[i]
    movsd %xmm0, (%rdx, %r10, 8)   # x2[i] = sum
    
    incq %r10
    jmp .L2_loop_i
    
.L2_done:
    ret
