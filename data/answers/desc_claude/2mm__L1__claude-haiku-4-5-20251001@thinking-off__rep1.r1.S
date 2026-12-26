.globl mm2
.p2align 4
mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp        # Adjust to maintain 16-byte alignment
    
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # [rbp+16] = B, [rbp+24] = C, [rbp+32] = D
    
    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # nl
    
    mov 16(%rbp), %r10      # B
    mov 24(%rbp), %r11      # C
    mov 32(%rbp), %rbx      # D
    
    movsd %xmm0, -8(%rbp)   # save alpha
    movsd %xmm1, -16(%rbp)  # save beta
    
    # Compute tmp = alpha * A * B
    xor %rax, %rax          # i = 0
.L_tmp_i:
    cmp %r12, %rax
    jge .L_tmp_done
    
    xor %rcx, %rcx          # j = 0
.L_tmp_j:
    cmp %r13, %rcx
    jge .L_tmp_i_next
    
    pxor %xmm2, %xmm2       # sum = 0
    xor %rdx, %rdx          # k = 0
    
.L_tmp_k:
    cmp %r14, %rdx
    jge .L_tmp_k_done
    
    # A[i*nk + k]
    mov %rax, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd (%r9,%rsi,8), %xmm3
    
    # B[k*nj + j]
    mov %rdx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd (%r10,%rsi,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp .L_tmp_k
    
.L_tmp_k_done:
    movsd -8(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    
    # tmp[i*nj + j] = result
    mov %rax, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd %xmm2, (%r8,%rsi,8)
    
    inc %rcx
    jmp .L_tmp_j
    
.L_tmp_i_next:
    inc %rax
    jmp .L_tmp_i
    
.L_tmp_done:
    # Compute D = beta * D + tmp * C
    xor %rax, %rax          # i = 0
.L_d_i:
    cmp %r12, %rax
    jge .L_done
    
    xor %rcx, %rcx          # j = 0
.L_d_j:
    cmp %r15, %rcx
    jge .L_d_i_next
    
    # D[i*nl + j]
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%rbx,%rsi,8), %xmm5
    
    movsd -16(%rbp), %xmm1
    mulsd %xmm1, %xmm5
    
    pxor %xmm2, %xmm2       # sum = 0
    xor %rdx, %rdx          # k = 0
    
.L_d_k:
    cmp %r13, %rdx
    jge .L_d_k_done
    
    # tmp[i*nj + k]
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r8,%rsi,8), %xmm3
    
    # C[k*nl + j]
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r11,%rsi,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp .L_d_k
    
.L_d_k_done:
    addsd %xmm5, %xmm2
    
    # D[i*nl + j] = result
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd %xmm2, (%rbx,%rsi,8)
    
    inc %rcx
    jmp .L_d_j
    
.L_d_i_next:
    inc %rax
    jmp .L_d_i
    
.L_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
