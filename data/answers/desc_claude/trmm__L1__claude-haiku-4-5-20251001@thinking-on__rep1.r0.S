.globl trmm
trmm:
    # rdi = m
    # rsi = n
    # xmm0 = alpha (double)
    # rdx = A
    # rcx = B
    
    test %rdi, %rdi
    jle .done
    test %rsi, %rsi
    jle .done
    
    xor %r9, %r9              # i = 0
.loop_i:
    cmp %rdi, %r9
    jge .done
    
    xor %r10, %r10            # j = 0
.loop_j:
    # Check remaining columns
    mov %rsi, %rax
    sub %r10, %rax
    cmp $4, %rax
    jl .process_remaining
    
    # Process 4 columns at once with AVX2
    vpxor %ymm1, %ymm1, %ymm1  # sum = 0
    
    mov %r9, %r11
    inc %r11                 # k = i + 1
.loop_k_avx:
    cmp %rdi, %r11
    jge .sum_done_avx
    
    # Load A[k][i] (single scalar)
    mov %r11, %rax
    imul %rdi, %rax           # k * m
    add %r9, %rax             # k * m + i
    movsd (%rdx,%rax,8), %xmm2  # A[k][i]
    
    # Load B[k][j..j+3] (4 doubles)
    mov %r11, %rax
    imul %rsi, %rax           # k * n
    add %r10, %rax            # k * n + j
    vmovupd (%rcx,%rax,8), %ymm3  # B[k][j..j+3]
    
    # Broadcast A[k][i] to all 4 positions
    vbroadcastsd %xmm2, %ymm2
    
    # Compute temp = A[k][i] * B[k][j..j+3]
    vmulpd %ymm3, %ymm2, %ymm4
    
    # sum += temp
    vaddpd %ymm4, %ymm1, %ymm1
    
    inc %r11
    jmp .loop_k_avx
    
.sum_done_avx:
    # Load B[i][j..j+3]
    mov %r9, %rax
    imul %rsi, %rax           # i * n
    add %r10, %rax            # i * n + j
    vmovupd (%rcx,%rax,8), %ymm2  # B[i][j..j+3]
    
    # B[i][j..j+3] = B[i][j..j+3] + sum
    vaddpd %ymm1, %ymm2, %ymm2
    
    # B[i][j..j+3] = alpha * B[i][j..j+3]
    vbroadcastsd %xmm0, %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    
    # Store B[i][j..j+3]
    vmovupd %ymm2, (%rcx,%rax,8)
    
    add $4, %r10
    jmp .loop_j
    
.process_remaining:
    cmp %rsi, %r10
    jge .next_i
    
    # Process single column
    pxor %xmm1, %xmm1         # sum = 0.0
    
    mov %r9, %r11
    inc %r11                 # k = i + 1
.loop_k_single:
    cmp %rdi, %r11
    jge .sum_done_single
    
    # Load A[k][i]
    mov %r11, %rax
    imul %rdi, %rax           # k * m
    add %r9, %rax             # k * m + i
    movsd (%rdx,%rax,8), %xmm2  # A[k][i]
    
    # Load B[k][j]
    mov %r11, %rax
    imul %rsi, %rax           # k * n
    add %r10, %rax            # k * n + j
    movsd (%rcx,%rax,8), %xmm3   # B[k][j]
    
    # sum += A[k][i] * B[k][j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .loop_k_single
    
.sum_done_single:
    # Load B[i][j]
    mov %r9, %rax
    imul %rsi, %rax           # i * n
    add %r10, %rax            # i * n + j
    movsd (%rcx,%rax,8), %xmm2   # B[i][j]
    
    # B[i][j] = B[i][j] + sum
    addsd %xmm1, %xmm2
    
    # B[i][j] = alpha * B[i][j]
    mulsd %xmm0, %xmm2
    
    # Store B[i][j]
    movsd %xmm2, (%rcx,%rax,8)
    
    inc %r10
    jmp .process_remaining
    
.next_i:
    inc %r9
    jmp .loop_i
    
.done:
    ret
