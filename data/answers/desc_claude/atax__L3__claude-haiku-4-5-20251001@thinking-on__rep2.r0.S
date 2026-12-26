.globl atax
atax:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8 = y
    # r9 = tmp

    # First pass: compute tmp = A * x
    xor %r10, %r10        # i = 0
.loop_i_1:
    cmp %rdi, %r10
    jge .done_pass1
    
    xorpd %xmm0, %xmm0    # sum = 0.0
    xor %r11, %r11        # j = 0
    
.loop_j_1:
    cmp %rsi, %r11
    jge .done_j_1
    
    mov %r10, %rax
    imul %rsi, %rax       # rax = i * n
    add %r11, %rax        # rax = i*n + j
    movsd (%rdx,%rax,8), %xmm1   # xmm1 = A[i*n + j]
    movsd (%rcx,%r11,8), %xmm2   # xmm2 = x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .loop_j_1
    
.done_j_1:
    movsd %xmm0, (%r9,%r10,8)    # tmp[i] = sum
    
    inc %r10
    jmp .loop_i_1
    
.done_pass1:
    # Second pass: compute y = A^T * tmp
    xor %r11, %r11        # j = 0
.loop_j_2:
    cmp %rsi, %r11
    jge .done
    
    xorpd %xmm0, %xmm0    # sum = 0.0
    xor %r10, %r10        # i = 0
    
.loop_i_2:
    cmp %rdi, %r10
    jge .done_i_2
    
    mov %r10, %rax
    imul %rsi, %rax       # rax = i * n
    add %r11, %rax        # rax = i*n + j
    movsd (%rdx,%rax,8), %xmm1   # xmm1 = A[i*n + j]
    movsd (%r9,%r10,8), %xmm2    # xmm2 = tmp[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp .loop_i_2
    
.done_i_2:
    movsd %xmm0, (%r8,%r11,8)    # y[j] = sum
    
    inc %r11
    jmp .loop_j_2
    
.done:
    ret
