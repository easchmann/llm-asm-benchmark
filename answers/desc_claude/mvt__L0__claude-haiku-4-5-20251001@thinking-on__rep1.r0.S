.globl mvt
mvt:
    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A

    # First loop: x1[i] += A[i*n + j] * y_1[j]
    xor %r10, %r10          # i = 0

.L_first_i:
    cmp %rdi, %r10
    jge .L_first_done
    
    movsd (%rsi, %r10, 8), %xmm0  # xmm0 = x1[i]
    
    xor %r11, %r11          # j = 0

.L_first_j:
    cmp %rdi, %r11
    jge .L_first_j_done
    
    mov %r10, %rax
    imulq %rdi, %rax        # rax = i * n
    addq %r11, %rax         # rax += j
    movsd (%r9, %rax, 8), %xmm1  # xmm1 = A[i*n + j]
    movsd (%rcx, %r11, 8), %xmm2  # xmm2 = y_1[j]
    
    mulsd %xmm2, %xmm1      # xmm1 *= xmm2
    addsd %xmm1, %xmm0      # xmm0 += xmm1
    
    incq %r11
    jmp .L_first_j

.L_first_j_done:
    movsd %xmm0, (%rsi, %r10, 8)  # x1[i] = xmm0
    
    incq %r10
    jmp .L_first_i

.L_first_done:
    
    # Second loop: x2[i] += A[j*n + i] * y_2[j]
    xor %r10, %r10          # i = 0

.L_second_i:
    cmp %rdi, %r10
    jge .L_second_done
    
    movsd (%rdx, %r10, 8), %xmm0  # xmm0 = x2[i]
    
    xor %r11, %r11          # j = 0

.L_second_j:
    cmp %rdi, %r11
    jge .L_second_j_done
    
    mov %r11, %rax
    imulq %rdi, %rax        # rax = j * n
    addq %r10, %rax         # rax += i
    movsd (%r9, %rax, 8), %xmm1  # xmm1 = A[j*n + i]
    movsd (%r8, %r11, 8), %xmm2  # xmm2 = y_2[j]
    
    mulsd %xmm2, %xmm1      # xmm1 *= xmm2
    addsd %xmm1, %xmm0      # xmm0 += xmm1
    
    incq %r11
    jmp .L_second_j

.L_second_j_done:
    movsd %xmm0, (%rdx, %r10, 8)  # x2[i] = xmm0
    
    incq %r10
    jmp .L_second_i

.L_second_done:
    ret
