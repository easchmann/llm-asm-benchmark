    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $40, %rsp    # Space for locals

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # stack offsets: 16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D
    
    # Save arguments to memory (since we need registers for loop counters)
    movq %rdi, -8(%rbp)      # ni
    movq %rsi, -16(%rbp)     # nj
    movq %rdx, -24(%rbp)     # nk
    movq %rcx, -32(%rbp)     # nl
    movq %r8, -40(%rbp)      # tmp
    movq %r9, -48(%rbp)      # A
    
    movq 16(%rbp), %r13      # B
    movq 24(%rbp), %r14      # C
    movq 32(%rbp), %r15      # D
    
    # Save alpha and beta to memory
    vmovsd %xmm0, -56(%rbp)  # alpha
    vmovsd %xmm1, -64(%rbp)  # beta

    # ========== First loop: compute tmp = alpha * A * B ==========
    xorq %rbx, %rbx          # i = 0
.L1_outer:
    movq -8(%rbp), %rax      # ni
    cmpq %rax, %rbx
    jge .L1_done
    
    xorq %r12, %r12          # j = 0
.L1_inner:
    movq -16(%rbp), %rax     # nj
    cmpq %rax, %r12
    jge .L1_next_i
    
    # tmp[i*nj + j] = 0
    movq %rbx, %rax
    imulq -16(%rbp), %rax    # i * nj
    addq %r12, %rax          # + j
    movq -40(%rbp), %rdi     # tmp
    leaq (%rdi,%rax,8), %rsi # &tmp[i*nj+j]
    vxorpd %xmm2, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)
    
    # k loop
    xorq %rcx, %rcx          # k = 0
.L1_k:
    movq -24(%rbp), %rax     # nk
    cmpq %rax, %rcx
    jge .L1_k_done
    
    # tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
    vmovsd -56(%rbp), %xmm3  # alpha
    
    # A[i*nk+k]
    movq %rbx, %rax
    imulq -24(%rbp), %rax    # i * nk
    addq %rcx, %rax          # + k
    movq -48(%rbp), %rdi     # A
    vmovsd (%rdi,%rax,8), %xmm4
    
    # B[k*nj+j]
    movq %rcx, %rax
    imulq -16(%rbp), %rax    # k * nj
    addq %r12, %rax          # + j
    vmovsd (%r13,%rax,8), %xmm5
    
    vmulpd %xmm4, %xmm3, %xmm6   # alpha * A
    vmulpd %xmm5, %xmm6, %xmm6   # * B
    vmovsd (%rsi), %xmm7
    vaddpd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%rsi)
    
    incq %rcx
    jmp .L1_k
.L1_k_done:
    
    incq %r12
    jmp .L1_inner
.L1_next_i:
    incq %rbx
    jmp .L1_outer
.L1_done:

    # ========== Second loop: D = beta * D + tmp * C ==========
    xorq %rbx, %rbx          # i = 0
.L2_outer:
    movq -8(%rbp), %rax      # ni
    cmpq %rax, %rbx
    jge .L2_done
    
    xorq %r12, %r12          # j = 0
.L2_inner:
    movq -32(%rbp), %rax     # nl
    cmpq %rax, %r12
    jge .L2_next_i
    
    # D[i*nl+j] *= beta
    movq %rbx, %rax
    imulq -32(%rbp), %rax    # i * nl
    addq %r12, %rax          # + j
    leaq (%r15,%rax,8), %rsi # &D[i*nl+j]
    vmovsd (%rsi), %xmm2
    vmovsd -64(%rbp), %xmm3  # beta
    vmulpd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)
    
    # k loop over nj
    xorq %rcx, %rcx          # k = 0
.L2_k:
    movq -16(%rbp), %rax     # nj
    cmpq %rax, %rcx
    jge .L2_k_done
    
    # D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    # tmp[i*nj+k]
    movq %rbx, %rax
    imulq -16(%rbp), %rax    # i * nj
    addq %rcx, %rax          # + k
    movq -40(%rbp), %rdi     # tmp
    vmovsd (%rdi,%rax,8), %xmm4
    
    # C[k*nl+j]
    movq %rcx, %rax
    imulq -32(%rbp), %rax    # k * nl
    addq %r12, %rax          # + j
    vmovsd (%r14,%rax,8), %xmm5
    
    vmulpd %xmm4, %xmm5, %xmm6
    vmovsd (%rsi), %xmm7
    vaddpd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%rsi)
    
    incq %rcx
    jmp .L2_k
.L2_k_done:
    
    incq %r12
    jmp .L2_inner
.L2_next_i:
    incq %rbx
    jmp .L2_outer
.L2_done:

    # Epilogue: restore callee-saved registers
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
