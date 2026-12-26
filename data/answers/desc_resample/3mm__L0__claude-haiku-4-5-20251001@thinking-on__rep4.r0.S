.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    # Save all arguments to local stack
    mov %rdi, -8(%rbp)    # ni
    mov %rsi, -16(%rbp)   # nj
    mov %rdx, -24(%rbp)   # nk
    mov %rcx, -32(%rbp)   # nl
    mov %r8, -40(%rbp)    # nm
    mov %r9, -48(%rbp)    # E
    mov 16(%rbp), %rax    # A
    mov %rax, -56(%rbp)
    mov 24(%rbp), %rax    # B
    mov %rax, -64(%rbp)
    mov 32(%rbp), %rax    # F
    mov %rax, -72(%rbp)
    mov 40(%rbp), %rax    # C
    mov %rax, -80(%rbp)
    mov 48(%rbp), %rax    # D
    mov %rax, -88(%rbp)
    mov 56(%rbp), %rax    # G
    mov %rax, -96(%rbp)
    
    # === Compute E = A * B ===
    xor %r12, %r12
.loop1_i:
    cmp -8(%rbp), %r12
    jge .end1_i
    
    xor %r13, %r13
.loop1_j:
    cmp -16(%rbp), %r13
    jge .end1_j
    
    vxorpd %xmm0, %xmm0, %xmm0
    
    xor %r14, %r14
.loop1_k:
    cmp -24(%rbp), %r14
    jge .end1_k
    
    # A[i*nk+k]
    mov %r12, %rax
    imul -24(%rbp), %rax
    add %r14, %rax
    mov -56(%rbp), %rcx
    vmovsd (%rcx, %rax, 8), %xmm1
    
    # B[k*nj+j]
    mov %r14, %rax
    imul -16(%rbp), %rax
    add %r13, %rax
    mov -64(%rbp), %rcx
    vmovsd (%rcx, %rax, 8), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r14
    jmp .loop1_k
    
.end1_k:
    # E[i*nj+j]
    mov %r12, %rax
    imul -16(%rbp), %rax
    add %r13, %rax
    mov -48(%rbp), %rcx
    vmovsd %xmm0, (%rcx, %rax, 8)
    
    inc %r13
    jmp .loop1_j
    
.end1_j:
    inc %r12
    jmp .loop1_i
    
.end1_i:
    
    # === Compute F = C * D ===
    xor %r12, %r12
.loop2_i:
    cmp -16(%rbp), %r12
    jge .end2_i
    
    xor %r13, %r13
.loop2_j:
    cmp -32(%rbp), %r13
    jge .end2_j
    
    vxorpd %xmm0, %xmm0, %xmm0
    
    xor %r14, %r14
.loop2_k:
    cmp -40(%rbp), %r14
    jge .end2_k
    
    # C[i*nm+k]
    mov %r12, %rax
    imul -40(%rbp), %rax
    add %r14, %rax
    mov -80(%rbp), %rcx
    vmovsd (%rcx, %rax, 8), %xmm1
    
    # D[k*nl+j]
    mov %r14, %rax
    imul -32(%rbp), %rax
    add %r13, %rax
    mov -88(%rbp), %rcx
    vmovsd (%rcx, %rax, 8), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r14
    jmp .loop2_k
    
.end2_k:
    # F[i*nl+j]
    mov %r12, %rax
    imul -32(%rbp), %rax
    add %r13, %rax
    mov -72(%rbp), %rcx
    vmovsd %xmm0, (%rcx, %rax, 8)
    
    inc %r13
    jmp .loop2_j
    
.end2_j:
    inc %r12
    jmp .loop2_i
    
.end2_i:
    
    # === Compute G = E * F ===
    xor %r12, %r12
.loop3_i:
    cmp -8(%rbp), %r12
    jge .end3_i
    
    xor %r13, %r13
.loop3_j:
    cmp -32(%rbp), %r13
    jge .end3_j
    
    vxorpd %xmm0, %xmm0, %xmm0
    
    xor %r14, %r14
.loop3_k:
    cmp -16(%rbp), %r14
    jge .end3_k
    
    # E[i*nj+k]
    mov %r12, %rax
    imul -16(%rbp), %rax
    add %r14, %rax
    mov -48(%rbp), %rcx
    vmovsd (%rcx, %rax, 8), %xmm1
    
    # F[k*nl+j]
    mov %r14, %rax
    imul -32(%rbp), %rax
    add %r13, %rax
    mov -72(%rbp), %rcx
    vmovsd (%rcx, %rax, 8), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r14
    jmp .loop3_k
    
.end3_k:
    # G[i*nl+j]
    mov %r12, %rax
    imul -32(%rbp), %rax
    add %r13, %rax
    mov -96(%rbp), %rcx
    vmovsd %xmm0, (%rcx, %rax, 8)
    
    inc %r13
    jmp .loop3_j
    
.end3_j:
    inc %r12
    jmp .loop3_i
    
.end3_i:
    
    leave
    ret
