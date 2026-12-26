.globl mm2
.text

mm2:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = alpha, r9 = beta
    # rsp+8 = tmp, rsp+16 = A, rsp+24 = B, rsp+32 = C, rsp+40 = D
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    mov %rdi, %r12           # r12 = ni
    mov %rsi, %r13           # r13 = nj
    mov %rdx, %r14           # r14 = nk
    mov %rcx, %r15           # r15 = nl
    
    movsd %xmm0, -8(%rbp)    # save alpha
    movsd %xmm1, -16(%rbp)   # save beta
    
    mov 16(%rbp), %rbx       # rbx = A
    mov 24(%rbp), %r8        # r8 = B
    mov 32(%rbp), %r9        # r9 = C
    mov 40(%rbp), %r10       # r10 = D
    mov 8(%rbp), %r11        # r11 = tmp
    
    # Phase 1: Compute tmp = alpha * A * B
    # tmp[i*nj + j] = alpha * sum(A[i*nk + k] * B[k*nj + j])
    
    xor %rax, %rax           # i = 0
.L_i_loop:
    cmp %r12, %rax
    jge .L_i_done
    
    xor %rcx, %rcx           # j = 0
.L_j_loop:
    cmp %r13, %rcx
    jge .L_j_next_i
    
    # Compute tmp[i*nj + j]
    xorpd %xmm0, %xmm0       # sum = 0.0
    xor %rdx, %rdx           # k = 0
    
.L_k_loop:
    cmp %r14, %rdx
    jge .L_k_done
    
    # A[i*nk + k]
    mov %rax, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd (%rbx,%rsi,8), %xmm1
    
    # B[k*nj + j]
    mov %rdx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd (%r8,%rsi,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_k_loop
    
.L_k_done:
    # Scale by alpha and store in tmp
    movsd -8(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    mov %rax, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r11,%rsi,8)
    
    inc %rcx
    jmp .L_j_loop
    
.L_j_next_i:
    inc %rax
    jmp .L_i_loop
    
.L_i_done:
    # Phase 2: Compute D = beta * D + tmp * C
    # D[i*nl + l] = beta * D[i*nl + l] + sum(tmp[i*nj + j] * C[j*nl + l])
    
    xor %rax, %rax           # i = 0
.L_i2_loop:
    cmp %r12, %rax
    jge .L_done
    
    xor %rcx, %rcx           # l = 0
.L_l_loop:
    cmp %r15, %rcx
    jge .L_l_next_i
    
    # Load D[i*nl + l] and scale by beta
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r10,%rsi,8), %xmm0
    movsd -16(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    # Compute sum(tmp[i*nj + j] * C[j*nl + l])
    xorpd %xmm2, %xmm2       # sum = 0.0
    xor %rdx, %rdx           # j = 0
    
.L_j2_loop:
    cmp %r13, %rdx
    jge .L_j2_done
    
    # tmp[i*nj + j]
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r11,%rsi,8), %xmm3
    
    # C[j*nl + l]
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r9,%rsi,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp .L_j2_loop
    
.L_j2_done:
    # Add to scaled D value
    addsd %xmm2, %xmm0
    
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r10,%rsi,8)
    
    inc %rcx
    jmp .L_l_loop
    
.L_l_next_i:
    inc %rax
    jmp .L_i2_loop
    
.L_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
