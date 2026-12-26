.globl mm3

mm3:
    # System V x86-64 ABI calling convention:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack: 8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F, 32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G
    
    push %rbp
    mov %rsp, %rbp
    sub $0x40, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, -0x08(%rbp)  # ni
    mov %rsi, -0x10(%rbp)  # nj
    mov %rdx, -0x18(%rbp)  # nk
    mov %rcx, -0x20(%rbp)  # nl
    mov %r8,  -0x28(%rbp)  # nm
    mov %r9,  -0x30(%rbp)  # E
    
    # Load pointers from stack arguments
    mov 16(%rbp), %r10     # A
    mov 24(%rbp), %r11     # B
    mov 32(%rbp), %r12     # F
    mov 40(%rbp), %r13     # C
    mov 48(%rbp), %r14     # D
    mov 56(%rbp), %r15     # G
    
    # First loop: E = A * B (ni x nj)
    xor %r9, %r9           # i = 0
loop1_i:
    cmp -0x08(%rbp), %r9   # i < ni
    jge loop1_end
    
    xor %r8, %r8           # j = 0
loop1_j:
    cmp -0x10(%rbp), %r8   # j < nj
    jge loop1_j_end
    
    # E[i*nj + j] = 0.0
    mov %r9, %rax
    imul -0x10(%rbp), %rax # i*nj
    add %r8, %rax          # i*nj + j
    pxor %xmm0, %xmm0
    mov -0x30(%rbp), %rbx  # E pointer
    movsd %xmm0, (%rbx, %rax, 8)
    
    xor %rcx, %rcx         # k = 0
loop1_k:
    cmp -0x18(%rbp), %rcx  # k < nk
    jge loop1_k_end
    
    # Load A[i*nk + k]
    mov %r9, %rax
    imul -0x18(%rbp), %rax # i*nk
    add %rcx, %rax         # i*nk + k
    movsd (%r10, %rax, 8), %xmm0
    
    # Load B[k*nj + j]
    mov %rcx, %rax
    imul -0x10(%rbp), %rax # k*nj
    add %r8, %rax          # k*nj + j
    movsd (%r11, %rax, 8), %xmm1
    
    # Multiply and accumulate
    mulsd %xmm1, %xmm0
    
    # E[i*nj + j] += product
    mov %r9, %rax
    imul -0x10(%rbp), %rax
    add %r8, %rax
    mov -0x30(%rbp), %rbx
    addsd (%rbx, %rax, 8), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    
    inc %rcx
    jmp loop1_k
    
loop1_k_end:
    inc %r8
    jmp loop1_j
    
loop1_j_end:
    inc %r9
    jmp loop1_i
    
loop1_end:
    # Second loop: F = C * D (nj x nl)
    xor %r9, %r9           # i = 0
loop2_i:
    cmp -0x10(%rbp), %r9   # i < nj
    jge loop2_end
    
    xor %r8, %r8           # j = 0
loop2_j:
    cmp -0x20(%rbp), %r8   # j < nl
    jge loop2_j_end
    
    # F[i*nl + j] = 0.0
    mov %r9, %rax
    imul -0x20(%rbp), %rax # i*nl
    add %r8, %rax          # i*nl + j
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r12, %rax, 8)
    
    xor %rcx, %rcx         # k = 0
loop2_k:
    cmp -0x28(%rbp), %rcx  # k < nm
    jge loop2_k_end
    
    # Load C[i*nm + k]
    mov %r9, %rax
    imul -0x28(%rbp), %rax # i*nm
    add %rcx, %rax         # i*nm + k
    movsd (%r13, %rax, 8), %xmm0
    
    # Load D[k*nl + j]
    mov %rcx, %rax
    imul -0x20(%rbp), %rax # k*nl
    add %r8, %rax          # k*nl + j
    movsd (%r14, %rax, 8), %xmm1
    
    # Multiply and accumulate
    mulsd %xmm1, %xmm0
    
    # F[i*nl + j] += product
    mov %r9, %rax
    imul -0x20(%rbp), %rax
    add %r8, %rax
    addsd (%r12, %rax, 8), %xmm0
    movsd %xmm0, (%r12, %rax, 8)
    
    inc %rcx
    jmp loop2_k
    
loop2_k_end:
    inc %r8
    jmp loop2_j
    
loop2_j_end:
    inc %r9
    jmp loop2_i
    
loop2_end:
    # Third loop: G = E * F (ni x nl)
    xor %r9, %r9           # i = 0
loop3_i:
    cmp -0x08(%rbp), %r9   # i < ni
    jge loop3_end
    
    xor %r8, %r8           # j = 0
loop3_j:
    cmp -0x20(%rbp), %r8   # j < nl
    jge loop3_j_end
    
    # G[i*nl + j] = 0.0
    mov %r9, %rax
    imul -0x20(%rbp), %rax # i*nl
    add %r8, %rax          # i*nl + j
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    
    xor %rcx, %rcx         # k = 0
loop3_k:
    cmp -0x10(%rbp), %rcx  # k < nj
    jge loop3_k_end
    
    # Load E[i*nj + k]
    mov %r9, %rax
    imul -0x10(%rbp), %rax # i*nj
    add %rcx, %rax         # i*nj + k
    mov -0x30(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm0
    
    # Load F[k*nl + j]
    mov %rcx, %rax
    imul -0x20(%rbp), %rax # k*nl
    add %r8, %rax          # k*nl + j
    movsd (%r12, %rax, 8), %xmm1
    
    # Multiply and accumulate
    mulsd %xmm1, %xmm0
    
    # G[i*nl + j] += product
    mov %r9, %rax
    imul -0x20(%rbp), %rax
    add %r8, %rax
    addsd (%r15, %rax, 8), %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    
    inc %rcx
    jmp loop3_k
    
loop3_k_end:
    inc %r8
    jmp loop3_j
    
loop3_j_end:
    inc %r9
    jmp loop3_i
    
loop3_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $0x40, %rsp
    pop %rbp
    ret
