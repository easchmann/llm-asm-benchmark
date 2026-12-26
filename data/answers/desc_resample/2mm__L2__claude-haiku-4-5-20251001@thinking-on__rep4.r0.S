.text
.globl mm2
mm2:
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load arguments
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # [rbp+16] = tmp, [rbp+24] = A, [rbp+32] = B, [rbp+40] = C, [rbp+48] = D
    
    mov 16(%rbp), %r8    # tmp
    mov 24(%rbp), %r9    # A
    mov 32(%rbp), %r10   # B
    mov 40(%rbp), %r11   # C
    mov 48(%rbp), %r12   # D
    
    # First: compute tmp = alpha * A * B
    xor %r13, %r13       # i = 0
.Lloop_i1:
    cmp %rdi, %r13
    jge .Lend_loop_i1
    
    xor %r14, %r14       # j = 0
.Lloop_j1:
    cmp %rsi, %r14
    jge .Lend_loop_j1
    
    # Compute dot product: tmp[i*nj+j] = sum(A[i*nk+k] * B[k*nj+j]) * alpha
    xorpd %xmm2, %xmm2   # sum = 0
    xor %r15, %r15       # k = 0
    
.Lloop_k1:
    cmp %rdx, %r15
    jge .Lend_loop_k1
    
    # Load A[i*nk + k]
    mov %r13, %rax
    imulq %rdx, %rax
    add %r15, %rax
    movsd (%r9, %rax, 8), %xmm3
    
    # Load B[k*nj + j]
    mov %r15, %rax
    imulq %rsi, %rax
    add %r14, %rax
    movsd (%r10, %rax, 8), %xmm4
    
    # Accumulate: sum += A[i*nk+k] * B[k*nj+j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .Lloop_k1
    
.Lend_loop_k1:
    # tmp[i*nj+j] = alpha * sum
    mulsd %xmm0, %xmm2
    
    mov %r13, %rax
    imulq %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp .Lloop_j1
    
.Lend_loop_j1:
    inc %r13
    jmp .Lloop_i1
    
.Lend_loop_i1:
    # Second: compute D = tmp * C + beta * D
    xor %r13, %r13       # i = 0
.Lloop_i2:
    cmp %rdi, %r13
    jge .Lend_loop_i2
    
    xor %r14, %r14       # l = 0
.Lloop_l:
    cmp %rcx, %r14
    jge .Lend_loop_l
    
    # Compute dot product: D[i*nl+l] = sum(tmp[i*nj+j] * C[j*nl+l]) + beta*D[i*nl+l]
    xorpd %xmm2, %xmm2   # sum = 0
    xor %r15, %r15       # j = 0
    
.Lloop_j2:
    cmp %rsi, %r15
    jge .Lend_loop_j2
    
    # Load tmp[i*nj + j]
    mov %r13, %rax
    imulq %rsi, %rax
    add %r15, %rax
    movsd (%r8, %rax, 8), %xmm3
    
    # Load C[j*nl + l]
    mov %r15, %rax
    imulq %rcx, %rax
    add %r14, %rax
    movsd (%r11, %rax, 8), %xmm4
    
    # Accumulate: sum += tmp[i*nj+j] * C[j*nl+l]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .Lloop_j2
    
.Lend_loop_j2:
    # Load D[i*nl+l]
    mov %r13, %rax
    imulq %rcx, %rax
    add %r14, %rax
    movsd (%r12, %rax, 8), %xmm3
    
    # D[i*nl+l] = sum + beta * D[i*nl+l]
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %r14
    jmp .Lloop_l
    
.Lend_loop_l:
    inc %r13
    jmp .Lloop_i2
    
.Lend_loop_i2:
    # Restore registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    pop %rbp
    ret
