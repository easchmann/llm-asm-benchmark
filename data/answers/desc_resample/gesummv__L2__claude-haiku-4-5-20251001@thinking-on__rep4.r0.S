.globl gesummv
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    # Compute tmp = A * x
    xor %r10, %r10        # i = 0
    
loop_tmp_i:
    cmp %r10, %rdi        # i < n?
    jge loop_tmp_i_end
    
    # Compute tmp[i] = sum(A[i, j] * x[j] for j = 0 to n-1)
    xorpd %xmm2, %xmm2   # sum = 0
    
    xor %r11, %r11        # j = 0
    
loop_tmp_j:
    cmp %r11, %rdi        # j < n?
    jge loop_tmp_j_end
    
    # A[i, j] is at address A + (i*n + j) * 8
    mov %r10, %rax
    imul %rdi, %rax       # i * n
    add %r11, %rax        # i * n + j
    
    movsd (%rsi, %rax, 8), %xmm3  # xmm3 = A[i, j]
    movsd (%r8, %r11, 8), %xmm4   # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3   # xmm3 = A[i, j] * x[j]
    addsd %xmm3, %xmm2   # sum += A[i, j] * x[j]
    
    inc %r11
    jmp loop_tmp_j
    
loop_tmp_j_end:
    # Store tmp[i]
    movsd %xmm2, (%rcx, %r10, 8)
    
    inc %r10
    jmp loop_tmp_i
    
loop_tmp_i_end:
    
    # Compute y = alpha * tmp + beta * (B * x)
    xor %r10, %r10        # i = 0
    
loop_y_i:
    cmp %r10, %rdi        # i < n?
    jge loop_y_i_end
    
    # Compute B_x[i] = sum(B[i, j] * x[j] for j = 0 to n-1)
    xorpd %xmm2, %xmm2   # sum = 0
    
    xor %r11, %r11        # j = 0
    
loop_y_j:
    cmp %r11, %rdi        # j < n?
    jge loop_y_j_end
    
    # B[i, j] is at address B + (i*n + j) * 8
    mov %r10, %rax
    imul %rdi, %rax       # i * n
    add %r11, %rax        # i * n + j
    
    movsd (%rdx, %rax, 8), %xmm3  # xmm3 = B[i, j]
    movsd (%r8, %r11, 8), %xmm4   # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3   # xmm3 = B[i, j] * x[j]
    addsd %xmm3, %xmm2   # sum += B[i, j] * x[j]
    
    inc %r11
    jmp loop_y_j
    
loop_y_j_end:
    # y[i] = alpha * tmp[i] + beta * B_x[i]
    
    movsd (%rcx, %r10, 8), %xmm3  # xmm3 = tmp[i]
    mulsd %xmm0, %xmm3           # xmm3 = alpha * tmp[i]
    
    mulsd %xmm1, %xmm2           # xmm2 = beta * B_x[i]
    
    addsd %xmm2, %xmm3           # xmm3 = alpha * tmp[i] + beta * B_x[i]
    
    movsd %xmm3, (%r9, %r10, 8)  # y[i] = result
    
    inc %r10
    jmp loop_y_i
    
loop_y_i_end:
    
    ret
