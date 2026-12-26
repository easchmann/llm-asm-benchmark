.globl gemver
gemver:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # [rbp+16] = w (after push rbp)
    # [rbp+24] = x
    # [rbp+32] = y
    # [rbp+40] = z
    
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save stack arguments to callee-saved registers
    mov 16(%rbp), %r12   # r12 = w
    mov 24(%rbp), %r13   # r13 = x
    mov 32(%rbp), %r14   # r14 = y
    mov 40(%rbp), %r15   # r15 = z
    
    # Save register arguments to callee-saved registers
    mov %rdi, %rbx       # rbx = n
    mov %rsi, %r10       # r10 = A
    mov %rdx, %r11       # r11 = u1
    mov %rcx, %rax       # rax = v1
    mov %r8, %rcx        # rcx = u2
    mov %r9, %rdx        # rdx = v2
    
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor %r8, %r8         # r8 = i
.loop1_i:
    cmp %rbx, %r8
    jge .step2
    
    movsd (%r11, %r8, 8), %xmm2   # xmm2 = u1[i]
    movsd (%rcx, %r8, 8), %xmm3   # xmm3 = u2[i]
    
    xor %r9, %r9         # r9 = j
.loop1_j:
    cmp %rbx, %r9
    jge .loop1_i_next
    
    mov %r8, %rsi
    imul %rbx, %rsi
    add %r9, %rsi        # rsi = i*n + j
    
    movsd (%r10, %rsi, 8), %xmm4   # xmm4 = A[i][j]
    movsd (%rax, %r9, 8), %xmm5    # xmm5 = v1[j]
    movsd (%rdx, %r9, 8), %xmm6    # xmm6 = v2[j]
    
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7             # xmm7 = u1[i]*v1[j]
    addsd %xmm4, %xmm7
    movsd %xmm3, %xmm4
    mulsd %xmm6, %xmm4             # xmm4 = u2[i]*v2[j]
    addsd %xmm4, %xmm7
    
    movsd %xmm7, (%r10, %rsi, 8)
    
    inc %r9
    jmp .loop1_j
    
.loop1_i_next:
    inc %r8
    jmp .loop1_i
    
.step2:
    # Step 2: x[i] += beta * sum_j(A[j][i] * y[j])
    xor %r8, %r8
.loop2_i:
    cmp %rbx, %r8
    jge .step3
    
    xorpd %xmm4, %xmm4
    
    xor %r9, %r9
.loop2_j:
    cmp %rbx, %r9
    jge .loop2_j_done
    
    mov %r9, %rsi
    imul %rbx, %rsi
    add %r8, %rsi        # rsi = j*n + i
    
    movsd (%r10, %rsi, 8), %xmm5   # xmm5 = A[j][i]
    movsd (%r14, %r9, 8), %xmm6    # xmm6 = y[j]
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %r9
    jmp .loop2_j
    
.loop2_j_done:
    mulsd %xmm1, %xmm4
    addsd (%r13, %r8, 8), %xmm4
    movsd %xmm4, (%r13, %r8, 8)
    
    inc %r8
    jmp .loop2_i
    
.step3:
    # Step 3: x[i] += z[i]
    xor %r8, %r8
.loop3:
    cmp %rbx, %r8
    jge .step4
    
    movsd (%r13, %r8, 8), %xmm4
    addsd (%r15, %r8, 8), %xmm4
    movsd %xmm4, (%r13, %r8, 8)
    
    inc %r8
    jmp .loop3
    
.step4:
    # Step 4: w[i] += alpha * sum_j(A[i][j] * x[j])
    xor %r8, %r8
.loop4_i:
    cmp %rbx, %r8
    jge .done
    
    xorpd %xmm4, %xmm4
    
    xor %r9, %r9
.loop4_j:
    cmp %rbx, %r9
    jge .loop4_j_done
    
    mov %r8, %rsi
    imul %rbx, %rsi
    add %r9, %rsi        # rsi = i*n + j
    
    movsd (%r10, %rsi, 8), %xmm5   # xmm5 = A[i][j]
    movsd (%r13, %r9, 8), %xmm6    # xmm6 = x[j]
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %r9
    jmp .loop4_j
    
.loop4_j_done:
    mulsd %xmm0, %xmm4
    addsd (%r12, %r8, 8), %xmm4
    movsd %xmm4, (%r12, %r8, 8)
    
    inc %r8
    jmp .loop4_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
