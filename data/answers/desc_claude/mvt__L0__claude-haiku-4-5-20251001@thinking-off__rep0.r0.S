.globl mvt
.type mvt, @function

mvt:
    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    # First loop: x1[i] += sum_j(A[i*n + j] * y_1[j])
    # Second loop: x2[i] += sum_j(A[j*n + i] * y_2[j])
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    # r12 = n
    # r13 = A
    mov %rdi, %r12
    mov %r9, %r13
    
    # First loop: x1[i] += sum_j(A[i*n + j] * y_1[j])
    xor %r10, %r10          # i = 0
    
.L_loop1_i:
    cmp %r12, %r10
    jge .L_loop1_done
    
    # Load x1[i]
    movsd (%rsi, %r10, 8), %xmm0
    
    xor %r11, %r11          # j = 0
    
.L_loop1_j:
    cmp %r12, %r11
    jge .L_loop1_j_done
    
    # A[i*n + j] = A[r10*r12 + r11]
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    # y_1[j] = y_1[r11]
    movsd (%rcx, %r11, 8), %xmm2
    
    # xmm0 += xmm1 * xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .L_loop1_j
    
.L_loop1_j_done:
    # Store x1[i]
    movsd %xmm0, (%rsi, %r10, 8)
    
    inc %r10
    jmp .L_loop1_i
    
.L_loop1_done:
    
    # Second loop: x2[i] += sum_j(A[j*n + i] * y_2[j])
    xor %r10, %r10          # i = 0
    
.L_loop2_i:
    cmp %r12, %r10
    jge .L_loop2_done
    
    # Load x2[i]
    movsd (%rdx, %r10, 8), %xmm0
    
    xor %r11, %r11          # j = 0
    
.L_loop2_j:
    cmp %r12, %r11
    jge .L_loop2_j_done
    
    # A[j*n + i] = A[r11*r12 + r10]
    mov %r11, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    # y_2[j] = y_2[r11]
    movsd (%r8, %r11, 8), %xmm2
    
    # xmm0 += xmm1 * xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .L_loop2_j
    
.L_loop2_j_done:
    # Store x2[i]
    movsd %xmm0, (%rdx, %r10, 8)
    
    inc %r10
    jmp .L_loop2_i
    
.L_loop2_done:
    
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
