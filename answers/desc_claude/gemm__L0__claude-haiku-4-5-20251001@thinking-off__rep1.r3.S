.globl gemm

gemm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp          # Keep 16-byte stack alignment (56 + 8 = 64)
    
    # System V x86-64 calling convention:
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, r9=C
    # 16(%rbp)=A, 24(%rbp)=B (stack args)
    
    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    movsd %xmm0, -8(%rbp) # save alpha at rbp-8
    movsd %xmm1, -16(%rbp)# save beta at rbp-16
    mov %r9, %r15         # r15 = C
    mov 16(%rbp), %rbx    # rbx = A
    mov 24(%rbp), %r10    # r10 = B
    mov %r10, -24(%rbp)   # save B at rbp-24
    
    xor %r8, %r8          # r8 = i = 0
    
.L_i_loop:
    cmp %r12, %r8
    jge .L_i_done
    
    mov %r8, %rax
    imul %r13, %rax       # rax = i * nj
    xor %r9, %r9          # r9 = j = 0
    movsd -16(%rbp), %xmm1 # xmm1 = beta
    
.L_j_scale_loop:
    cmp %r13, %r9
    jge .L_j_scale_done
    
    mov %rax, %r10
    add %r9, %r10         # r10 = i*nj + j
    movsd (%r15,%r10,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%r10,8)
    
    inc %r9
    jmp .L_j_scale_loop
    
.L_j_scale_done:
    
    xor %r9, %r9          # r9 = k = 0
    movsd -8(%rbp), %xmm2 # xmm2 = alpha
    
.L_k_loop:
    cmp %r14, %r9
    jge .L_k_done
    
    mov %r8, %rax
    imul %r14, %rax       # rax = i * nk
    add %r9, %rax         # rax = i*nk + k
    movsd (%rbx,%rax,8), %xmm0 # xmm0 = A[i*nk + k]
    
    xor %r10, %r10        # r10 = j = 0
    mov -24(%rbp), %r11   # r11 = B
    
.L_j_inner_loop:
    cmp %r13, %r10
    jge .L_j_inner_done
    
    mov %r9, %rax
    imul %r13, %rax       # rax = k * nj
    add %r10, %rax        # rax = k*nj + j
    movsd (%r11,%rax,8), %xmm1 # xmm1 = B[k*nj + j]
    
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3    # xmm3 = A[i*nk+k] * B[k*nj+j]
    mulsd %xmm2, %xmm3    # xmm3 *= alpha
    
    mov %r8, %rax
    imul %r13, %rax       # rax = i * nj
    add %r10, %rax        # rax = i*nj + j
    movsd (%r15,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r15,%rax,8)
    
    inc %r10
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
