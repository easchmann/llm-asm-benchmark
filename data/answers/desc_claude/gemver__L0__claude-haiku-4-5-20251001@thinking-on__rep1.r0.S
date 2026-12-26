.text
.globl gemver
gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $16, %rsp
    movsd %xmm0, 0(%rsp)   # alpha
    movsd %xmm1, 8(%rsp)   # beta
    
    # Arguments in registers:
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # Stack args (accessed via rbp):
    # [rbp+16] = w
    # [rbp+24] = x
    # [rbp+32] = y
    # [rbp+40] = z
    
    # Move stack arguments to callee-saved registers
    mov %r8, %r10          # u2
    mov %r9, %r11          # v2
    mov 16(%rbp), %r12     # w
    mov 24(%rbp), %r13     # x
    mov 32(%rbp), %r14     # y
    mov 40(%rbp), %r15     # z
    
    test %rdi, %rdi
    jle .L_end
    
    # ====== PHASE 1: A = A + u1*v1^T + u2*v2^T ======
    xor %rax, %rax
.L_p1_i:
    cmp %rdi, %rax
    jge .L_p1_done
    
    movsd (%rdx, %rax, 8), %xmm2   # u1[i]
    movsd (%r10, %rax, 8), %xmm3   # u2[i]
    
    mov %rax, %r6
    imul %rdi, %r6         # r6 = i * n
    lea (%rsi, %r6, 8), %r6  # r6 = &A[i*n]
    
    xor %rbx, %rbx
.L_p1_j:
    cmp %rdi, %rbx
    jge .L_p1_j_done
    
    movsd (%rcx, %rbx, 8), %xmm4   # v1[j]
    movsd (%r11, %rbx, 8), %xmm5   # v2[j]
    movsd (%r6, %rbx, 8), %xmm7    # A[i*n + j]
    
    movsd %xmm2, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    
    movsd %xmm3, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    
    movsd %xmm7, (%r6, %rbx, 8)
    
    inc %rbx
    jmp .L_p1_j
.L_p1_j_done:
    inc %rax
    jmp .L_p1_i
.L_p1_done:

    # ====== PHASE 2: x = x + beta * A^T * y ======
    movsd 8(%rsp), %xmm1   # beta
    
    xor %rax, %rax
.L_p2_i:
    cmp %rdi, %rax
    jge .L_p2_done
    
    movsd (%r13, %rax, 8), %xmm6   # x[i]
    
    xor %rbx, %rbx
.L_p2_j:
    cmp %rdi, %rbx
    jge .L_p2_j_done
    
    mov %rbx, %r6
    imul %rdi, %r6         # r6 = j * n
    add %rax, %r6          # r6 = j * n + i
    
    movsd (%rsi, %r6, 8), %xmm4    # A[j*n + i]
    movsd (%r14, %rbx, 8), %xmm5   # y[j]
    
    movsd %xmm1, %xmm7    # beta
    mulsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    inc %rbx
    jmp .L_p2_j
.L_p2_j_done:
    movsd %xmm6, (%r13, %rax, 8)   # x[i]
    inc %rax
    jmp .L_p2_i
.L_p2_done:

    # ====== PHASE 3: x = x + z ======
    xor %rax, %rax
.L_p3:
    cmp %rdi, %rax
    jge .L_p3_done
    
    movsd (%r13, %rax, 8), %xmm6   # x[i]
    addsd (%r15, %rax, 8), %xmm6   # z[i]
    movsd %xmm6, (%r13, %rax, 8)
    
    inc %rax
    jmp .L_p3
.L_p3_done:

    # ====== PHASE 4: w = w + alpha * A * x ======
    movsd 0(%rsp), %xmm0   # alpha
    
    xor %rax, %rax
.L_p4_i:
    cmp %rdi, %rax
    jge .L_p4_done
    
    movsd (%r12, %rax, 8), %xmm6   # w[i]
    
    mov %rax, %r6
    imul %rdi, %r6         # r6 = i * n
    lea (%rsi, %r6, 8), %r6  # r6 = &A[i*n]
    
    xor %rbx, %rbx
.L_p4_j:
    cmp %rdi, %rbx
    jge .L_p4_j_done
    
    movsd (%r6, %rbx, 8), %xmm4    # A[i*n + j]
    movsd (%r13, %rbx, 8), %xmm5   # x[j]
    
    movsd %xmm0, %xmm7    # alpha
    mulsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    inc %rbx
    jmp .L_p4_j
.L_p4_j_done:
    movsd %xmm6, (%r12, %rax, 8)   # w[i]
    inc %rax
    jmp .L_p4_i
.L_p4_done:

.L_end:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
