.globl gemver
gemver:
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers we use
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load stack arguments into registers
    # After pushq rbp: [rbp+16] = w, [rbp+24] = x, [rbp+32] = y, [rbp+40] = z
    movq 16(%rbp), %r12   # w
    movq 24(%rbp), %r13   # x
    movq 32(%rbp), %r14   # y
    movq 40(%rbp), %r15   # z
    
    # Register allocation (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # r10 = i (loop counter)
    # r11 = j (loop counter)
    # r12 = w
    # r13 = x
    # r14 = y
    # r15 = z
    
    testq %rdi, %rdi
    jz .L_done
    
    # ====== STEP 1: Update A ======
    xorq %r10, %r10  # i = 0
.L_step1_i:
    cmpq %rdi, %r10
    jge .L_step1_done
    
    movsd (%rdx, %r10, 8), %xmm2  # u1[i]
    movsd (%r8, %r10, 8), %xmm3   # u2[i]
    
    xorq %r11, %r11  # j = 0
.L_step1_j:
    cmpq %rdi, %r11
    jge .L_step1_j_done
    
    # offset = (i*n + j)*8
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    shlq $3, %rax
    
    movsd (%rsi, %rax), %xmm4    # A[i][j]
    movsd (%rcx, %r11, 8), %xmm5   # v1[j]
    movsd (%r9, %r11, 8), %xmm6  # v2[j]
    
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm4, (%rsi, %rax)
    
    incq %r11
    jmp .L_step1_j
    
.L_step1_j_done:
    incq %r10
    jmp .L_step1_i
    
.L_step1_done:
    # ====== STEP 2: Update x (first pass) ======
    xorq %r10, %r10  # i = 0
.L_step2_i:
    cmpq %rdi, %r10
    jge .L_step2_done
    
    pxor %xmm4, %xmm4  # sum = 0.0
    
    xorq %r11, %r11  # j = 0
.L_step2_j:
    cmpq %rdi, %r11
    jge .L_step2_j_done
    
    # offset = (j*n + i)*8
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r10, %rax
    shlq $3, %rax
    
    movsd (%rsi, %rax), %xmm5    # A[j][i]
    movsd (%r14, %r11, 8), %xmm6  # y[j]
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %r11
    jmp .L_step2_j
    
.L_step2_j_done:
    mulsd %xmm1, %xmm4  # sum *= beta
    
    movsd (%r13, %r10, 8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r13, %r10, 8)
    
    incq %r10
    jmp .L_step2_i
    
.L_step2_done:
    # ====== STEP 3: Update x (second pass) ======
    xorq %r10, %r10
.L_step3_i:
    cmpq %rdi, %r10
    jge .L_step3_done
    
    movsd (%r13, %r10, 8), %xmm4  # x[i]
    movsd (%r15, %r10, 8), %xmm5  # z[i]
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r13, %r10, 8)
    
    incq %r10
    jmp .L_step3_i
    
.L_step3_done:
    # ====== STEP 4: Update w ======
    xorq %r10, %r10
.L_step4_i:
    cmpq %rdi, %r10
    jge .L_step4_done
    
    pxor %xmm4, %xmm4  # sum = 0.0
    
    xorq %r11, %r11
.L_step4_j:
    cmpq %rdi, %r11
    jge .L_step4_j_done
    
    # offset = (i*n + j)*8
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    shlq $3, %rax
    
    movsd (%rsi, %rax), %xmm5    # A[i][j]
    movsd (%r13, %r11, 8), %xmm6  # x[j]
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %r11
    jmp .L_step4_j
    
.L_step4_j_done:
    mulsd %xmm0, %xmm4  # sum *= alpha
    
    movsd (%r12, %r10, 8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r12, %r10, 8)
    
    incq %r10
    jmp .L_step4_i
    
.L_step4_done:
.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
