.globl mm2

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # r8 = tmp
    # r9 = A
    # stack+8 = B
    # stack+16 = C
    # stack+24 = D
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp            # Allocate space for local variables
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load B, C, D from stack
    mov 16(%rbp), %r10       # B
    mov 24(%rbp), %r11       # C
    mov 32(%rbp), %r12       # D
    
    # Save alpha and beta on stack
    movsd %xmm0, -8(%rbp)    # alpha at -8(%rbp)
    movsd %xmm1, -16(%rbp)   # beta at -16(%rbp)
    
    # ni in rdi, nj in rsi, nk in rdx, nl in rcx
    # tmp in r8, A in r9, B in r10, C in r11, D in r12
    
    xor %r13, %r13           # i = 0
    
    # First loop: compute tmp = alpha * A * B
loop_i1:
    cmp %rdi, %r13
    jge done_tmp
    
    xor %r14, %r14           # j = 0
    
loop_j1:
    cmp %rsi, %r14
    jge next_i1
    
    # tmp[i*nj + j] = 0.0
    xorpd %xmm3, %xmm3
    
    xor %r15, %r15           # k = 0
    
loop_k1:
    cmp %rdx, %r15
    jge store_tmp
    
    # A[i*nk + k]
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r9, %rax, 8), %xmm4
    
    # B[k*nj + j]
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r10, %rax, 8), %xmm5
    
    # xmm3 += alpha * A[i*nk+k] * B[k*nj+j]
    movsd -8(%rbp), %xmm2    # alpha
    mulsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm3
    
    inc %r15
    jmp loop_k1
    
store_tmp:
    # tmp[i*nj + j] = xmm3
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm3, (%r8, %rax, 8)
    
    inc %r14
    jmp loop_j1
    
next_i1:
    inc %r13
    jmp loop_i1
    
done_tmp:
    # Second loop: D = beta * D + tmp * C
    xor %r13, %r13           # i = 0
    
loop_i2:
    cmp %rdi, %r13
    jge done
    
    xor %r14, %r14           # j = 0
    
loop_j2:
    cmp %rcx, %r14
    jge next_i2
    
    # D[i*nl + j] *= beta
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12, %rax, 8), %xmm3
    movsd -16(%rbp), %xmm2   # beta
    mulsd %xmm2, %xmm3
    
    # D[i*nl + j] += sum over k of tmp[i*nj + k] * C[k*nl + j]
    xor %r15, %r15           # k = 0
    
loop_k2:
    cmp %rsi, %r15
    jge store_d
    
    # tmp[i*nj + k]
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8, %rax, 8), %xmm4
    
    # C[k*nl + j]
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11, %rax, 8), %xmm5
    
    # xmm3 += tmp[i*nj+k] * C[k*nl+j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r15
    jmp loop_k2
    
store_d:
    # D[i*nl + j] = xmm3
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd %xmm3, (%r12, %rax, 8)
    
    inc %r14
    jmp loop_j2
    
next_i2:
    inc %r13
    jmp loop_i2
    
done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    add $32, %rsp
    pop %rbp
    ret
