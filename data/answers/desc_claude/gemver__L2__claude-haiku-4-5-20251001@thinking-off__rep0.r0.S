.globl gemver
gemver:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # rsp+8 = w
    # rsp+16 = x
    # rsp+24 = y
    # rsp+32 = z
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = n
    mov %rdi, %r12              # r12 = n
    movsd %xmm0, -8(%rbp)       # save alpha
    movsd %xmm1, -16(%rbp)      # save beta
    
    # Get arguments from stack
    mov 48(%rbp), %r13          # r13 = w
    mov 56(%rbp), %r14          # r14 = x
    mov 64(%rbp), %r15          # r15 = y
    mov 72(%rbp), %r10          # r10 = z
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # Loop: for i = 0; i < n; i++
    #   for j = 0; j < n; j++
    #     A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    xor %r11, %r11              # r11 = i
.L_outer_a:
    cmp %r12, %r11
    jge .L_end_outer_a
    
    movsd (%rdx, %r11, 8), %xmm2    # xmm2 = u1[i]
    movsd (%r8, %r11, 8), %xmm3     # xmm3 = u2[i]
    
    xor %rbx, %rbx              # rbx = j
.L_inner_a:
    cmp %r12, %rbx
    jge .L_end_inner_a
    
    mov %r11, %rax
    imul %r12, %rax
    add %rbx, %rax              # rax = i*n + j
    
    movsd (%rcx, %rbx, 8), %xmm4    # xmm4 = v1[j]
    movsd (%r9, %rbx, 8), %xmm5     # xmm5 = v2[j]
    
    movsd (%rsi, %rax, 8), %xmm6    # xmm6 = A[i*n+j]
    
    movsd %xmm2, %xmm7
    mulsd %xmm4, %xmm7              # xmm7 = u1[i]*v1[j]
    movsd %xmm3, %xmm8
    mulsd %xmm5, %xmm8              # xmm8 = u2[i]*v2[j]
    
    addsd %xmm7, %xmm6
    addsd %xmm8, %xmm6              # xmm6 = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
    movsd %xmm6, (%rsi, %rax, 8)
    
    inc %rbx
    jmp .L_inner_a
    
.L_end_inner_a:
    inc %r11
    jmp .L_outer_a
    
.L_end_outer_a:
    
    # Step 2: x = x + beta*A^T*y + z
    # for i = 0; i < n; i++
    #   temp = 0
    #   for j = 0; j < n; j++
    #     temp += A[j*n + i]*y[j]
    #   x[i] += beta*temp + z[i]
    
    xor %r11, %r11              # r11 = i
.L_outer_x:
    cmp %r12, %r11
    jge .L_end_outer_x
    
    xorpd %xmm2, %xmm2          # xmm2 = temp = 0
    xor %rbx, %rbx              # rbx = j
    
.L_inner_x:
    cmp %r12, %rbx
    jge .L_end_inner_x
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r11, %rax              # rax = j*n + i
    
    movsd (%rsi, %rax, 8), %xmm3    # xmm3 = A[j*n+i]
    movsd (%r15, %rbx, 8), %xmm4    # xmm4 = y[j]
    
    mulsd %xmm4, %xmm3              # xmm3 = A[j*n+i]*y[j]
    addsd %xmm3, %xmm2              # temp += A[j*n+i]*y[j]
    
    inc %rbx
    jmp .L_inner_x
    
.L_end_inner_x:
    movsd -16(%rbp), %xmm3      # xmm3 = beta
    mulsd %xmm3, %xmm2              # xmm2 = beta*temp
    
    movsd (%r10, %r11, 8), %xmm3    # xmm3 = z[i]
    addsd %xmm3, %xmm2              # xmm2 = beta*temp + z[i]
    
    movsd (%r14, %r11, 8), %xmm3    # xmm3 = x[i]
    addsd %xmm2, %xmm3              # xmm3 = x[i] + beta*temp + z[i]
    movsd %xmm3, (%r14, %r11, 8)
    
    inc %r11
    jmp .L_outer_x
    
.L_end_outer_x:
    
    # Step 3: w = w + alpha*A*x
    # for i = 0; i < n; i++
    #   temp = 0
    #   for j = 0; j < n; j++
    #     temp += A[i*n + j]*x[j]
    #   w[i] += alpha*temp
    
    xor %r11, %r11              # r11 = i
.L_outer_w:
    cmp %r12, %r11
    jge .L_end_outer_w
    
    xorpd %xmm2, %xmm2          # xmm2 = temp = 0
    xor %rbx, %rbx              # rbx = j
    
.L_inner_w:
    cmp %r12, %rbx
    jge .L_end_inner_w
    
    mov %r11, %rax
    imul %r12, %rax
    add %rbx, %rax              # rax = i*n + j
    
    movsd (%rsi, %rax, 8), %xmm3    # xmm3 = A[i*n+j]
    movsd (%r14, %rbx, 8), %xmm4    # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3              # xmm3 = A[i*n+j]*x[j]
    addsd %xmm3, %xmm2              # temp += A[i*n+j]*x[j]
    
    inc %rbx
    jmp .L_inner_w
    
.L_end_inner_w:
    movsd -8(%rbp), %xmm3       # xmm3 = alpha
    mulsd %xmm3, %xmm2              # xmm2 = alpha*temp
    
    movsd (%r13, %r11, 8), %xmm3    # xmm3 = w[i]
    addsd %xmm2, %xmm3              # xmm3 = w[i] + alpha*temp
    movsd %xmm3, (%r13, %r11, 8)
    
    inc %r11
    jmp .L_outer_w
    
.L_end_outer_w:
    
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
