.globl gemver
gemver:
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp               # Local space for alpha and beta
    
    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments in registers (System V AMD64 ABI):
    # rdi = n
    # rsi = alpha
    # rdx = beta
    # rcx = A
    # r8 = u1
    # r9 = v1
    # Stack: 16(%rbp) = u2, 24(%rbp) = v2, 32(%rbp) = w, 40(%rbp) = x, 48(%rbp) = y, 56(%rbp) = z
    
    mov %rdi, %r12              # r12 = n
    movsd %xmm0, -8(%rbp)       # save alpha on stack
    movsd %xmm1, -16(%rbp)      # save beta on stack
    
    mov 16(%rbp), %r13          # r13 = u2
    mov 24(%rbp), %r14          # r14 = v2
    mov 32(%rbp), %r15          # r15 = w
    mov 40(%rbp), %rbx          # rbx = x
    mov 48(%rbp), %r10          # r10 = y
    mov 56(%rbp), %r11          # r11 = z
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    xor %rax, %rax              # rax = i
.L_outer_a:
    cmp %r12, %rax
    jge .L_end_outer_a
    
    movsd (%r8, %rax, 8), %xmm2    # xmm2 = u1[i]
    movsd (%r13, %rax, 8), %xmm3   # xmm3 = u2[i]
    
    xor %rdx, %rdx              # rdx = j
.L_inner_a:
    cmp %r12, %rdx
    jge .L_end_inner_a
    
    mov %rax, %rsi
    imul %r12, %rsi
    add %rdx, %rsi              # rsi = i*n + j
    
    movsd (%r9, %rdx, 8), %xmm4    # xmm4 = v1[j]
    movsd (%r14, %rdx, 8), %xmm5   # xmm5 = v2[j]
    
    movsd (%rcx, %rsi, 8), %xmm6   # xmm6 = A[i*n+j]
    
    movsd %xmm2, %xmm7
    mulsd %xmm4, %xmm7             # xmm7 = u1[i]*v1[j]
    movsd %xmm3, %xmm8
    mulsd %xmm5, %xmm8             # xmm8 = u2[i]*v2[j]
    
    addsd %xmm7, %xmm6
    addsd %xmm8, %xmm6             # xmm6 = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
    movsd %xmm6, (%rcx, %rsi, 8)
    
    inc %rdx
    jmp .L_inner_a
    
.L_end_inner_a:
    inc %rax
    jmp .L_outer_a
    
.L_end_outer_a:
    
    # Step 2: x = x + beta*A^T*y + z
    xor %rax, %rax              # rax = i
.L_outer_x:
    cmp %r12, %rax
    jge .L_end_outer_x
    
    xorpd %xmm2, %xmm2          # xmm2 = temp = 0
    xor %rdx, %rdx              # rdx = j
    
.L_inner_x:
    cmp %r12, %rdx
    jge .L_end_inner_x
    
    mov %rdx, %rsi
    imul %r12, %rsi
    add %rax, %rsi              # rsi = j*n + i
    
    movsd (%rcx, %rsi, 8), %xmm3   # xmm3 = A[j*n+i]
    movsd (%r10, %rdx, 8), %xmm4   # xmm4 = y[j]
    
    mulsd %xmm4, %xmm3             # xmm3 = A[j*n+i]*y[j]
    addsd %xmm3, %xmm2             # temp += A[j*n+i]*y[j]
    
    inc %rdx
    jmp .L_inner_x
    
.L_end_inner_x:
    movsd -16(%rbp), %xmm3     # xmm3 = beta
    mulsd %xmm3, %xmm2             # xmm2 = beta*temp
    
    movsd (%r11, %rax, 8), %xmm3   # xmm3 = z[i]
    addsd %xmm3, %xmm2             # xmm2 = beta*temp + z[i]
    
    movsd (%rbx, %rax, 8), %xmm3   # xmm3 = x[i]
    addsd %xmm2, %xmm3             # xmm3 = x[i] + beta*temp + z[i]
    movsd %xmm3, (%rbx, %rax, 8)
    
    inc %rax
    jmp .L_outer_x
    
.L_end_outer_x:
    
    # Step 3: w = w + alpha*A*x
    xor %rax, %rax              # rax = i
.L_outer_w:
    cmp %r12, %rax
    jge .L_end_outer_w
    
    xorpd %xmm2, %xmm2          # xmm2 = temp = 0
    xor %rdx, %rdx              # rdx = j
    
.L_inner_w:
    cmp %r12, %rdx
    jge .L_end_inner_w
    
    mov %rax, %rsi
    imul %r12, %rsi
    add %rdx, %rsi              # rsi = i*n + j
    
    movsd (%rcx, %rsi, 8), %xmm3   # xmm3 = A[i*n+j]
    movsd (%rbx, %rdx, 8), %xmm4   # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3             # xmm3 = A[i*n+j]*x[j]
    addsd %xmm3, %xmm2             # temp += A[i*n+j]*x[j]
    
    inc %rdx
    jmp .L_inner_w
    
.L_end_inner_w:
    movsd -8(%rbp), %xmm3      # xmm3 = alpha
    mulsd %xmm3, %xmm2             # xmm2 = alpha*temp
    
    movsd (%r15, %rax, 8), %xmm3   # xmm3 = w[i]
    addsd %xmm2, %xmm3             # xmm3 = w[i] + alpha*temp
    movsd %xmm3, (%r15, %rax, 8)
    
    inc %rax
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
