.globl gemm

gemm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Stack alignment: after push rbp (8), we have 6 more pushes = 48 bytes, total 56
    # We need 16-byte alignment, so 56 is not aligned. Add 8 more.
    sub $8, %rsp
    
    # System V x86-64 calling convention:
    # rdi=ni, rsi=nj, rdx=nk, rcx=alpha (wait, alpha is in xmm0)
    # rax is rcx in System V, but for floating point:
    # xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
    
    # Actually, checking the original: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta
    # Then rcx=C, r8=A, r9=B (next integer args)
    
    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    movsd %xmm0, -8(%rbp) # save alpha
    movsd %xmm1, -16(%rbp)# save beta
    mov %rcx, %r15        # r15 = C
    mov %r8, %rbx         # rbx = A
    mov %r9, %r10         # r10 = B
    
    xor %r8, %r8          # r8 = i = 0
    
.L_i_loop:
    cmp %r12, %r8
    jge .L_i_done
    
    # Scale C row by beta
    mov %r8, %rax
    imul %r13, %rax       # rax = i * nj
    xor %r9, %r9          # r9 = j = 0
    movsd -16(%rbp), %xmm1 # xmm1 = beta
    
.L_j_scale_loop:
    cmp %r13, %r9
    jge .L_j_scale_done
    
    mov %rax, %rcx
    add %r9, %rcx         # rcx = i*nj + j
    movsd (%r15,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%rcx,8)
    
    inc %r9
    jmp .L_j_scale_loop
    
.L_j_scale_done:
    
    xor %r9, %r9          # r9 = k = 0
    movsd -8(%rbp), %xmm2 # xmm2 = alpha
    
.L_k_loop:
    cmp %r14, %r9
    jge .L_k_done
    
    # Load A[i*nk + k]
    mov %r8, %rax
    imul %r14, %rax       # rax = i * nk
    add %r9, %rax         # rax = i*nk + k
    movsd (%rbx,%rax,8), %xmm0 # xmm0 = A[i*nk + k]
    
    xor %r11, %r11        # r11 = j = 0
    
.L_j_inner_loop:
    cmp %r13, %r11
    jge .L_j_inner_done
    
    # Load B[k*nj + j]
    mov %r9, %rax
    imul %r13, %rax       # rax = k * nj
    add %r11, %rax        # rax = k*nj + j
    movsd (%r10,%rax,8), %xmm1 # xmm1 = B[k*nj + j]
    
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3    # xmm3 = A[i*nk+k] * B[k*nj+j]
    mulsd %xmm2, %xmm3    # xmm3 *= alpha
    
    # Update C[i*nj + j]
    mov %r8, %rax
    imul %r13, %rax       # rax = i * nj
    add %r11, %rax        # rax = i*nj + j
    movsd (%r15,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r15,%rax,8)
    
    inc %r11
    jmp .L_j_inner_loop
    
.L_j_inner_done:
    inc %r9
    jmp .L_k_loop
    
.L_k_done:
    inc %r8
    jmp .L_i_loop
    
.L_i_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
