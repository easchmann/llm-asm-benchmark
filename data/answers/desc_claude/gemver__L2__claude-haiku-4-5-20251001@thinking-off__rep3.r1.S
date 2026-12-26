.globl gemver

gemver:
    # rdi = n
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # rax = w (passed on stack at 8(%rsp) after ret addr and saved regs)
    # rbx = x (passed on stack at 16(%rsp))
    # r10 = y (passed on stack at 24(%rsp))
    # r11 = z (passed on stack at 32(%rsp))
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load pointers from stack
    mov 48(%rsp), %rax    # w
    mov 56(%rsp), %rbx    # x
    mov 64(%rsp), %r10    # y
    mov 72(%rsp), %r11    # z
    
    # Save alpha and beta in callee-saved registers
    movsd %xmm0, %xmm8    # alpha
    movsd %xmm1, %xmm9    # beta
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = A
    mov %rdx, %r14        # r14 = u1
    mov %rcx, %r15        # r15 = v1
    
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    # For each i from 0 to n-1:
    #   For each j from 0 to n-1:
    #     A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j]
    
    xor %rdi, %rdi        # i = 0
.L1_i_loop:
    cmp %r12, %rdi
    jge .L1_done
    
    # u1[i]
    movsd (%r14, %rdi, 8), %xmm2
    # u2[i]
    movsd (%r8, %rdi, 8), %xmm3
    
    xor %rsi, %rsi        # j = 0
.L1_j_loop:
    cmp %r12, %rsi
    jge .L1_i_next
    
    # Compute linear index: i*n + j
    mov %rdi, %rdx
    imul %r12, %rdx
    add %rsi, %rdx
    
    # A[i*n + j]
    movsd (%r13, %rdx, 8), %xmm4
    
    # v1[j]
    movsd (%r15, %rsi, 8), %xmm5
    # v2[j]
    movsd (%r9, %rsi, 8), %xmm6
    
    # A[i*n + j] += u1[i] * v1[j]
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm4
    
    # A[i*n + j] += u2[i] * v2[j]
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm4, (%r13, %rdx, 8)
    
    inc %rsi
    jmp .L1_j_loop
    
.L1_i_next:
    inc %rdi
    jmp .L1_i_loop
    
.L1_done:
    # Step 2: x = x + beta * A^T * y + z
    # For each i from 0 to n-1:
    #   sum = 0
    #   For each j from 0 to n-1:
    #     sum += A[j*n + i] * y[j]
    #   x[i] += beta * sum + z[i]
    
    xor %rdi, %rdi        # i = 0
.L2_i_loop:
    cmp %r12, %rdi
    jge .L2_done
    
    xorpd %xmm2, %xmm2   # sum = 0
    
    xor %rsi, %rsi        # j = 0
.L2_j_loop:
    cmp %r12, %rsi
    jge .L2_i_calc
    
    # A[j*n + i]
    mov %rsi, %rdx
    imul %r12, %rdx
    add %rdi, %rdx
    movsd (%r13, %rdx, 8), %xmm3
    
    # y[j]
    movsd (%r10, %rsi, 8), %xmm4
    
    # sum += A[j*n + i] * y[j]
    movsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    inc %rsi
    jmp .L2_j_loop
    
.L2_i_calc:
    # x[i] += beta * sum + z[i]
    movsd (%rbx, %rdi, 8), %xmm3
    
    movsd %xmm9, %xmm4   # beta
    mulsd %xmm2, %xmm4   # beta * sum
    
    movsd (%r11, %rdi, 8), %xmm5  # z[i]
    addsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    movsd %xmm3, (%rbx, %rdi, 8)
    
    inc %rdi
    jmp .L2_i_loop
    
.L2_done:
    # Step 3: w = w + alpha * A * x
    # For each i from 0 to n-1:
    #   sum = 0
    #   For each j from 0 to n-1:
    #     sum += A[i*n + j] * x[j]
    #   w[i] += alpha * sum
    
    xor %rdi, %rdi        # i = 0
.L3_i_loop:
    cmp %r12, %rdi
    jge .L3_done
    
    xorpd %xmm2, %xmm2   # sum = 0
    
    xor %rsi, %rsi        # j = 0
.L3_j_loop:
    cmp %r12, %rsi
    jge .L3_i_calc
    
    # A[i*n + j]
    mov %rdi, %rdx
    imul %r12, %rdx
    add %rsi, %rdx
    movsd (%r13, %rdx, 8), %xmm3
    
    # x[j]
    movsd (%rbx, %rsi, 8), %xmm4
    
    # sum += A[i*n + j] * x[j]
    movsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    inc %rsi
    jmp .L3_j_loop
    
.L3_i_calc:
    # w[i] += alpha * sum
    movsd (%rax, %rdi, 8), %xmm3
    
    movsd %xmm8, %xmm4   # alpha
    mulsd %xmm2, %xmm4   # alpha * sum
    addsd %xmm4, %xmm3
    
    movsd %xmm3, (%rax, %rdi, 8)
    
    inc %rdi
    jmp .L3_i_loop
    
.L3_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
