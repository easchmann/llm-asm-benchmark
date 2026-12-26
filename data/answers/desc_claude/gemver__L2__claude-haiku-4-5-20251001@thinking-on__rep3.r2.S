.globl gemver
.section .text

gemver:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save parameters in callee-saved registers
    movq %rdi, %r12         # n
    movq %rsi, %r13         # A
    movsd %xmm0, %xmm14     # alpha
    movsd %xmm1, %xmm15     # beta
    
    # Stack parameters
    movq 16(%rbp), %r14     # w
    movq 24(%rbp), %r15     # x
    movq 32(%rbp), %r10     # y
    movq 40(%rbp), %rbx     # z
    
    # %rdx = u1
    # %rcx = v1
    # %r8 = u2
    # %r9 = v2
    
    # ===== STEP 1: A = A + u1*v1^T + u2*v2^T =====
    xorq %r11, %r11         # i = 0
.L1_i:
    cmpq %r12, %r11
    jge .L1_end
    
    movsd (%rdx, %r11, 8), %xmm0    # u1[i]
    movsd (%r8, %r11, 8), %xmm1     # u2[i]
    
    xorq %rsi, %rsi         # j = 0
.L1_j:
    cmpq %r12, %rsi
    jge .L1_i_next
    
    movsd (%rcx, %rsi, 8), %xmm2    # v1[j]
    movsd (%r9, %rsi, 8), %xmm3     # v2[j]
    
    movapd %xmm0, %xmm4
    mulsd %xmm2, %xmm4              # u1[i]*v1[j]
    movapd %xmm1, %xmm5
    mulsd %xmm3, %xmm5              # u2[i]*v2[j]
    addsd %xmm5, %xmm4
    
    movq %r11, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    addsd (%r13, %rax, 8), %xmm4
    movsd %xmm4, (%r13, %rax, 8)
    
    incq %rsi
    jmp .L1_j
.L1_i_next:
    incq %r11
    jmp .L1_i
.L1_end:
    
    # ===== STEP 2: x = x + beta*A^T*y + z =====
    xorq %r11, %r11         # i = 0
.L2_i:
    cmpq %r12, %r11
    jge .L2_end
    
    xorpd %xmm0, %xmm0      # sum = 0
    xorq %rsi, %rsi         # j = 0
.L2_j:
    cmpq %r12, %rsi
    jge .L2_j_done
    
    movq %rsi, %rax
    imulq %r12, %rax
    addq %r11, %rax
    movsd (%r13, %rax, 8), %xmm2    # A[j*n + i] = A^T[i,j]
    movsd (%r10, %rsi, 8), %xmm3    # y[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    incq %rsi
    jmp .L2_j
.L2_j_done:
    mulsd %xmm15, %xmm0             # beta * sum
    movsd (%rbx, %r11, 8), %xmm1    # z[i]
    addsd %xmm1, %xmm0
    movsd (%r15, %r11, 8), %xmm2    # x[i]
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r15, %r11, 8)
    
    incq %r11
    jmp .L2_i
.L2_end:
    
    # ===== STEP 3: w = w + alpha*A*x =====
    xorq %r11, %r11         # i = 0
.L3_i:
    cmpq %r12, %r11
    jge .L3_end
    
    xorpd %xmm0, %xmm0      # sum = 0
    xorq %rsi, %rsi         # j = 0
.L3_j:
    cmpq %r12, %rsi
    jge .L3_j_done
    
    movq %r11, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    movsd (%r13, %rax, 8), %xmm2    # A[i*n + j]
    movsd (%r15, %rsi, 8), %xmm3    # x[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    incq %rsi
    jmp .L3_j
.L3_j_done:
    mulsd %xmm14, %xmm0             # alpha * sum
    movsd (%r14, %r11, 8), %xmm1    # w[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14, %r11, 8)
    
    incq %r11
    jmp .L3_i
.L3_end:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    movq %rbp, %rsp
    popq %rbp
    ret
