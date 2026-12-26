.globl gesummv
gesummv:
    # Arguments in System V x86-64 ABI:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A (n x n matrix, row-major)
    # rdx = B (n x n matrix, row-major)
    # rcx = tmp (scratch space, n elements)
    # r8 = x (input vector, n elements)
    # r9 = y (output vector, n elements)
    
    # Phase 1: tmp = A * x (matrix-vector multiply)
    xor r10d, r10d          # i = 0
    
.L_tmp_i_loop:
    cmp r10d, edi           # if (i >= n) break
    jge .L_tmp_i_done
    
    vpxor ymm2, ymm2, ymm2  # accumulator = 0 (4 doubles)
    xor r11d, r11d          # j = 0
    lea r12d, [edi - 4]     # r12 = n - 4 (threshold for AVX)
    
.L_tmp_i_avx_loop:
    cmp r11d, r12d          # if (j > n - 4) break
    jg .L_tmp_i_tail
    
    mov eax, r10d
    imul eax, edi           # eax = i * n
    add eax, r11d           # eax = i*n + j
    
    vmovupd ymm3, [rsi + rax*8]  # Load 4 elements of A[i*n+j:i*n+j+4]
    vmovupd ymm4, [r8 + r11*8]   # Load 4 elements of x[j:j+4]
    vmulpd ymm3, ymm3, ymm4      # Element-wise multiply
    vaddpd ymm2, ymm2, ymm3      # Accumulate
    
    add r11d, 4
    jmp .L_tmp_i_avx_loop
    
.L_tmp_i_tail:
    cmp r11d, edi
    jge .L_tmp_i_hsum
    
    mov eax, r10d
    imul eax, edi
    add eax, r11d
    
    movsd xmm5, [rsi + rax*8]
    movsd xmm6, [r8 + r11*8]
    mulsd xmm5, xmm6
    addsd xmm2, xmm5
    
    inc r11d
    jmp .L_tmp_i_tail
    
.L_tmp_i_hsum:
    # Horizontal sum: ymm2[0] + ymm2[1] + ymm2[2] + ymm2[3]
    vextractf128 xmm3, ymm2, 1
    vaddpd xmm2, xmm2, xmm3
    vhaddpd xmm2, xmm2, xmm2
    
    movsd [rcx + r10*8], xmm2
    
    inc r10d
    jmp .L_tmp_i_loop
    
.L_tmp_i_done:
    
    # Phase 2: y = alpha * tmp + beta * B * x
    xor r10d, r10d
    
.L_y_i_loop:
    cmp r10d, edi
    jge .L_y_i_done
    
    vpxor ymm2, ymm2, ymm2
    xor r11d, r11d
    lea r12d, [edi - 4]
    
.L_y_i_avx_loop:
    cmp r11d, r12d
    jg .L_y_i_tail
    
    mov eax, r10d
    imul eax, edi
    add eax, r11d
    
    vmovupd ymm3, [rdx + rax*8]  # Load 4 elements of B[i*n+j:i*n+j+4]
    vmovupd ymm4, [r8 + r11*8]   # Load 4 elements of x[j:j+4]
    vmulpd ymm3, ymm3, ymm4
    vaddpd ymm2, ymm2, ymm3
    
    add r11d, 4
    jmp .L_y_i_avx_loop
    
.L_y_i_tail:
    cmp r11d, edi
    jge .L_y_i_hsum
    
    mov eax, r10d
    imul eax, edi
    add eax, r11d
    
    movsd xmm5, [rdx + rax*8]
    movsd xmm6, [r8 + r11*8]
    mulsd xmm5, xmm6
    addsd xmm2, xmm5
    
    inc r11d
    jmp .L_y_i_tail
    
.L_y_i_hsum:
    vextractf128 xmm3, ymm2, 1
    vaddpd xmm2, xmm2, xmm3
    vhaddpd xmm2, xmm2, xmm2
    
    # y[i] = alpha * tmp[i] + beta * sum
    movsd xmm3, [rcx + r10*8]
    mulsd xmm3, xmm0
    mulsd xmm2, xmm1
    addsd xmm3, xmm2
    
    movsd [r9 + r10*8], xmm3
    
    inc r10d
    jmp .L_y_i_loop
    
.L_y_i_done:
    ret
