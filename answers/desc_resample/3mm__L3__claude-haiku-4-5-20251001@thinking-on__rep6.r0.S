.globl mm3
mm3:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    
    # Save callee-saved registers
    mov %rbx, -8(%rbp)
    mov %r12, -16(%rbp)
    mov %r13, -24(%rbp)
    mov %r14, -32(%rbp)
    mov %r15, -40(%rbp)
    
    # Save parameters to local stack space
    mov %rdi, -48(%rbp)   # ni
    mov %rsi, -56(%rbp)   # nj
    mov %rdx, -64(%rbp)   # nk
    mov %rcx, -72(%rbp)   # nl
    mov %r8, -80(%rbp)    # nm
    mov %r9, -88(%rbp)    # E pointer
    
    # Load pointer parameters from stack
    mov 16(%rbp), %r12    # A pointer
    mov 24(%rbp), %r13    # B pointer
    mov 32(%rbp), %r14    # F pointer
    mov 40(%rbp), %r15    # C pointer
    mov 48(%rbp), %r10    # D pointer
    mov 56(%rbp), %r11    # G pointer
    
    # Phase 1: E = A * B (ni x nk) * (nk x nj) = (ni x nj)
    xor %rax, %rax        # i = 0
.loop1_i:
    cmp -48(%rbp), %rax
    jge .loop1_i_end
    
    xor %rbx, %rbx        # j = 0
.loop1_j:
    cmp -56(%rbp), %rbx
    jge .loop1_j_end
    
    xorpd %xmm0, %xmm0    # sum = 0
    
    xor %rcx, %rcx        # k = 0
.loop1_k:
    cmp -64(%rbp), %rcx
    jge .loop1_k_end
    
    # A[i*nk + k]
    mov %rax, %rdx
    imul -64(%rbp), %rdx
    add %rcx, %rdx
    shl $3, %rdx
    movsd (%r12, %rdx), %xmm1
    
    # B[k*nj + j]
    mov %rcx, %rdx
    imul -56(%rbp), %rdx
    add %rbx, %rdx
    shl $3, %rdx
    movsd (%r13, %rdx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop1_k
    
.loop1_k_end:
    # E[i*nj + j] = sum
    mov %rax, %rdx
    imul -56(%rbp), %rdx
    add %rbx, %rdx
    shl $3, %rdx
    mov -88(%rbp), %r8
    movsd %xmm0, (%r8, %rdx)
    
    inc %rbx
    jmp .loop1_j
    
.loop1_j_end:
    inc %rax
    jmp .loop1_i
    
.loop1_i_end:
    
    # Phase 2: F = C * D (nj x nm) * (nm x nl) = (nj x nl)
    xor %rax, %rax        # j = 0
.loop2_j:
    cmp -56(%rbp), %rax
    jge .loop2_j_end
    
    xor %rbx, %rbx        # l = 0
.loop2_l:
    cmp -72(%rbp), %rbx
    jge .loop2_l_end
    
    xorpd %xmm0, %xmm0    # sum = 0
    
    xor %rcx, %rcx        # m = 0
.loop2_m:
    cmp -80(%rbp), %rcx
    jge .loop2_m_end
    
    # C[j*nm + m]
    mov %rax, %rdx
    imul -80(%rbp), %rdx
    add %rcx, %rdx
    shl $3, %rdx
    movsd (%r15, %rdx), %xmm1
    
    # D[m*nl + l]
    mov %rcx, %rdx
    imul -72(%rbp), %rdx
    add %rbx, %rdx
    shl $3, %rdx
    movsd (%r10, %rdx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop2_m
    
.loop2_m_end:
    # F[j*nl + l] = sum
    mov %rax, %rdx
    imul -72(%rbp), %rdx
    add %rbx, %rdx
    shl $3, %rdx
    movsd %xmm0, (%r14, %rdx)
    
    inc %rbx
    jmp .loop2_l
    
.loop2_l_end:
    inc %rax
    jmp .loop2_j
    
.loop2_j_end:
    
    # Phase 3: G = E * F (ni x nj) * (nj x nl) = (ni x nl)
    xor %rax, %rax        # i = 0
.loop3_i:
    cmp -48(%rbp), %rax
    jge .loop3_i_end
    
    xor %rbx, %rbx        # l = 0
.loop3_l:
    cmp -72(%rbp), %rbx
    jge .loop3_l_end
    
    xorpd %xmm0, %xmm0    # sum = 0
    
    xor %rcx, %rcx        # j = 0
.loop3_j:
    cmp -56(%rbp), %rcx
    jge .loop3_j_end
    
    # E[i*nj + j]
    mov %rax, %rdx
    imul -56(%rbp), %rdx
    add %rcx, %rdx
    shl $3, %rdx
    mov -88(%rbp), %r8
    movsd (%r8, %rdx), %xmm1
    
    # F[j*nl + l]
    mov %rcx, %rdx
    imul -72(%rbp), %rdx
    add %rbx, %rdx
    shl $3, %rdx
    movsd (%r14, %rdx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop3_j
    
.loop3_j_end:
    # G[i*nl + l] = sum
    mov %rax, %rdx
    imul -72(%rbp), %rdx
    add %rbx, %rdx
    shl $3, %rdx
    movsd %xmm0, (%r11, %rdx)
    
    inc %rbx
    jmp .loop3_l
    
.loop3_l_end:
    inc %rax
    jmp .loop3_i
    
.loop3_i_end:
    
    # Restore registers
    mov -8(%rbp), %rbx
    mov -16(%rbp), %r12
    mov -24(%rbp), %r13
    mov -32(%rbp), %r14
    mov -40(%rbp), %r15
    
    leave
    ret
