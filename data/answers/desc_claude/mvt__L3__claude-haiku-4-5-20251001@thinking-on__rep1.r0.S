.globl mvt
mvt:
    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    # Part 1: x1 += A * y_1
    xor %r10, %r10      # i = 0
    
.L_loop1_i:
    cmp %rdi, %r10      # if i >= n, exit
    jge .L_end_loop1
    
    movsd (%rsi, %r10, 8), %xmm0  # xmm0 = x1[i]
    xorpd %xmm1, %xmm1  # xmm1 = 0.0 (accumulator)
    
    xor %r11, %r11      # j = 0
    
.L_loop1_j:
    cmp %rdi, %r11      # if j >= n, exit inner loop
    jge .L_end_loop1_j
    
    # Calculate offset for A[i*n+j]
    mov %r10, %rax
    imul %rdi, %rax     # rax = i * n
    add %r11, %rax      # rax = i*n + j
    shl $3, %rax        # rax *= 8 (convert to byte offset)
    
    movsd (%r9, %rax), %xmm2    # xmm2 = A[i*n+j]
    movsd (%rcx, %r11, 8), %xmm3 # xmm3 = y_1[j]
    
    mulsd %xmm3, %xmm2  # xmm2 = A[i*n+j] * y_1[j]
    addsd %xmm2, %xmm1  # accumulate
    
    inc %r11
    jmp .L_loop1_j
    
.L_end_loop1_j:
    addsd %xmm1, %xmm0  # x1[i] += sum
    movsd %xmm0, (%rsi, %r10, 8)  # store x1[i]
    
    inc %r10
    jmp .L_loop1_i
    
.L_end_loop1:
    # Part 2: x2 += A^T * y_2
    xor %r10, %r10      # j = 0
    
.L_loop2_j:
    cmp %rdi, %r10      # if j >= n, exit
    jge .L_end_loop2
    
    movsd (%rdx, %r10, 8), %xmm0  # xmm0 = x2[j]
    xorpd %xmm1, %xmm1  # xmm1 = 0.0 (accumulator)
    
    xor %r11, %r11      # i = 0
    
.L_loop2_i:
    cmp %rdi, %r11      # if i >= n, exit inner loop
    jge .L_end_loop2_i
    
    # Calculate offset for A[i*n+j]
    mov %r11, %rax
    imul %rdi, %rax     # rax = i * n
    add %r10, %rax      # rax = i*n + j
    shl $3, %rax        # rax *= 8 (convert to byte offset)
    
    movsd (%r9, %rax), %xmm2    # xmm2 = A[i*n+j]
    movsd (%r8, %r11, 8), %xmm3  # xmm3 = y_2[i]
    
    mulsd %xmm3, %xmm2  # xmm2 = A[i*n+j] * y_2[i]
    addsd %xmm2, %xmm1  # accumulate
    
    inc %r11
    jmp .L_loop2_i
    
.L_end_loop2_i:
    addsd %xmm1, %xmm0  # x2[j] += sum
    movsd %xmm0, (%rdx, %r10, 8)  # store x2[j]
    
    inc %r10
    jmp .L_loop2_j
    
.L_end_loop2:
    ret
