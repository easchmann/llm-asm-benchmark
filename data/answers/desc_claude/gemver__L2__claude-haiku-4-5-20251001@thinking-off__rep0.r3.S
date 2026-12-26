.globl gemver
gemver:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = A
    # r8 = u1
    # r9 = v1
    # 16(%rbp) = u2
    # 24(%rbp) = v2
    # 32(%rbp) = w
    # 40(%rbp) = x
    # 48(%rbp) = y
    # 56(%rbp) = z
    
    mov %rdi, %r12              # r12 = n
    movsd %xmm0, -8(%rbp)       # save alpha on stack
    movsd %xmm1, -16(%rbp)      # save beta on stack
    
    mov %rcx, %rax              # rax = A
    mov %r8, %r13               # r13 = u1
    mov %r9, %r14               # r14 = v1
    mov 16(%rbp), %r8           # r8 = u2
    mov 24(%rbp), %r9           # r9 = v2
    mov 32(%rbp), %r10          # r10 = w
    mov 40(%rbp), %r11          # r11 = x
    mov 48(%rbp), %rbx          # rbx = y
    mov 56(%rbp), %rcx          # rcx = z
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    xor %rdi, %rdi              # rdi = i
.L_loop1_i:
    cmp %r12, %rdi
    jge .L_end1
    
    movsd (%r13, %rdi, 8), %xmm2    # xmm2 = u1[i]
    movsd (%r8, %rdi, 8), %xmm3     # xmm3 = u2[i]
    
    xor %rsi, %rsi              # rsi = j
.L_loop1_j:
    cmp %r12, %rsi
    jge .L_end1_j
    
    mov %rdi, %rdx
    imul %r12, %rdx
    add %rsi, %rdx              # rdx = i*n + j
    
    movsd (%r14, %rsi, 8), %xmm4    # xmm4 = v1[j]
    movsd (%r9, %rsi, 8), %xmm5     # xmm5 = v2[j]
    
    movsd (%rax, %rdx, 8), %xmm6    # xmm6 = A[i*n+j]
    
    movsd %xmm2, %xmm7
    mulsd %xmm4, %xmm7              # xmm7 = u1[i]*v1[j]
    movsd %xmm3, %xmm8
    mulsd %xmm5, %xmm8              # xmm8 = u2[i]*v2[j]
    
    addsd %xmm7, %xmm6
    addsd %xmm8, %xmm6              # xmm6 += u1[i]*v1[j] + u2[i]*v2[j]
    movsd %xmm6, (%rax, %rdx, 8)
    
    inc %rsi
    jmp .L_loop1_j
    
.L_end1_j:
    inc %rdi
    jmp .L_loop1_i
    
.L_end1:
    
    # Step 2: x = x + beta*A^T*y + z
    xor %rdi, %rdi              # rdi = i
.L_loop2_i:
    cmp %r12, %rdi
    jge .L_end2
    
    xorpd %xmm2, %xmm2          # xmm2 = sum = 0
    xor %rsi, %rsi              # rsi = j
    
.L_loop2_j:
    cmp %r12, %rsi
    jge .L_end2_j
    
    mov %rsi, %rdx
    imul %r12, %rdx
    add %rdi, %rdx              # rdx = j*n + i (A^T[i,j] = A[j,i])
    
    movsd (%rax, %rdx, 8), %xmm3    # xmm3 = A[j*n+i]
    movsd (%rbx, %rsi, 8), %xmm4    # xmm4 = y[j]
    
    mulsd %xmm4, %xmm3              # xmm3 = A[j*n+i]*y[j]
    addsd %xmm3, %xmm2              # sum += A[j*n+i]*y[j]
    
    inc %rsi
    jmp .L_loop2_j
    
.L_end2_j:
    movsd -16(%rbp), %xmm3      # xmm3 = beta
    mulsd %xmm3, %xmm2              # xmm2 = beta*sum
    
    movsd (%rcx, %rdi, 8), %xmm3    # xmm3 = z[i]
    addsd %xmm3, %xmm2              # xmm2 = beta*sum + z[i]
    
    movsd (%r11, %rdi, 8), %xmm3    # xmm3 = x[i]
    addsd %xmm2, %xmm3              # xmm3 = x[i] + beta*sum + z[i]
    movsd %xmm3, (%r11, %rdi, 8)
    
    inc %rdi
    jmp .L_loop2_i
    
.L_end2:
    
    # Step 3: w = w + alpha*A*x
    xor %rdi, %rdi              # rdi = i
.L_loop3_i:
    cmp %r12, %rdi
    jge .L_end3
    
    xorpd %xmm2, %xmm2          # xmm2 = sum = 0
    xor %rsi, %rsi              # rsi = j
    
.L_loop3_j:
    cmp %r12, %rsi
    jge .L_end3_j
    
    mov %rdi, %rdx
    imul %r12, %rdx
    add %rsi, %rdx              # rdx = i*n + j
    
    movsd (%rax, %rdx, 8), %xmm3    # xmm3 = A[i*n+j]
    movsd (%r11, %rsi, 8), %xmm4    # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3              # xmm3 = A[i*n+j]*x[j]
    addsd %xmm3, %xmm2              # sum += A[i*n+j]*x[j]
    
    inc %rsi
    jmp .L_loop3_j
    
.L_end3_j:
    movsd -8(%rbp), %xmm3       # xmm3 = alpha
    mulsd %xmm3, %xmm2              # xmm2 = alpha*sum
    
    movsd (%r10, %rdi, 8), %xmm3    # xmm3 = w[i]
    addsd %xmm2, %xmm3              # xmm3 = w[i] + alpha*sum
    movsd %xmm3, (%r10, %rdi, 8)
    
    inc %rdi
    jmp .L_loop3_i
    
.L_end3:
    
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
