.globl trmm
trmm:
    # Arguments:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A
    # rcx = B
    
    xorq %r8, %r8           # i = 0
.L_i_loop:
    cmpq %rdi, %r8          # while i < m
    jge .L_done
    
    xorq %r9, %r9           # j = 0
.L_j_loop:
    cmpq %rsi, %r9          # while j < n
    jge .L_next_i
    
    # Load B[i,j]
    movq %r8, %r10
    imulq %rsi, %r10        # r10 = i * n
    addq %r9, %r10          # r10 = i * n + j
    movsd (%rcx, %r10, 8), %xmm1
    
    # Compute sum of A[k,i] * B[k,j] for k > i
    xorpd %xmm2, %xmm2     # sum = 0
    movq %r8, %r10
    incq %r10               # k = i + 1
    
.L_k_loop:
    cmpq %rdi, %r10         # while k < m
    jge .L_k_done
    
    # Load A[k,i]
    movq %r10, %r11
    imulq %rdi, %r11        # r11 = k * m
    addq %r8, %r11          # r11 = k * m + i
    movsd (%rdx, %r11, 8), %xmm3
    
    # Load B[k,j]
    movq %r10, %r11
    imulq %rsi, %r11        # r11 = k * n
    addq %r9, %r11          # r11 = k * n + j
    movsd (%rcx, %r11, 8), %xmm4
    
    # Accumulate: sum += A[k,i] * B[k,j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r10
    jmp .L_k_loop
    
.L_k_done:
    # B[i,j] = alpha * (B[i,j] + sum)
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    # Store B[i,j]
    movq %r8, %r10
    imulq %rsi, %r10        # r10 = i * n
    addq %r9, %r10          # r10 = i * n + j
    movsd %xmm1, (%rcx, %r10, 8)
    
    incq %r9
    jmp .L_j_loop
    
.L_next_i:
    incq %r8
    jmp .L_i_loop
    
.L_done:
    ret
