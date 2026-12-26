    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Function prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # stack +16 = B, +24 = C, +32 = D
    
    movq %rdi, %r12          # r12 = ni
    movq %rsi, %r13          # r13 = nj
    movq %rdx, %r14          # r14 = nk
    movq %rcx, %r15          # r15 = nl
    
    movq 16(%rbp), %rbx      # rbx = B
    movq 24(%rbp), %r10      # r10 = C
    movq 32(%rbp), %r11      # r11 = D
    
    # Save alpha and beta
    vmovsd %xmm0, -8(%rbp)   # save alpha
    vmovsd %xmm1, -16(%rbp)  # save beta (adjust stack later)

    # First loop: compute tmp
    xorq %rax, %rax          # i = 0
.L1_outer:
    cmpq %r12, %rax
    jge .L1_done
    
    xorq %rcx, %rcx          # j = 0
.L1_inner:
    cmpq %r13, %rcx
    jge .L1_next_i
    
    # tmp[i*nj + j] = 0
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    leaq (%r8,%rdx,8), %rsi  # &tmp[i*nj+j]
    vxorpd %xmm2, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)
    
    # k loop
    xorq %rdi, %rdi          # k = 0
.L1_k:
    cmpq %r14, %rdi
    jge .L1_k_done
    
    # tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
    # Load alpha
    vmovsd -8(%rbp), %xmm3
    # Load A[i*nk+k]
    movq %rax, %rdx
    imulq %r14, %rdx
    addq %rdi, %rdx
    leaq (%r9,%rdx,8), %rdx
    vmovsd (%rdx), %xmm4
    # Load B[k*nj+j]
    movq %rdi, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    leaq (%rbx,%rdx,8), %rdx
    vmovsd (%rdx), %xmm5
    
    vmulpd %xmm4, %xmm3, %xmm6   # alpha * A
    vmulpd %xmm5, %xmm6, %xmm6   # * B
    vmovsd (%rsi), %xmm7
    vaddpd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%rsi)
    
    incq %rdi
    jmp .L1_k
.L1_k_done:
    
    incq %rcx
    jmp .L1_inner
.L1_next_i:
    incq %rax
    jmp .L1_outer
.L1_done:

    # Second loop: update D
    xorq %rax, %rax          # i = 0
.L2_outer:
    cmpq %r12, %rax
    jge .L2_done
    
    xorq %rcx, %rcx          # j = 0
.L2_inner:
    cmpq %r15, %rcx
    jge .L2_next_i
    
    # D[i*nl+j] *= beta
    movq %rax, %rdx
    imulq %r15, %rdx
    addq %rcx, %rdx
    leaq (%r11,%rdx,8), %rsi  # &D[i*nl+j]
    vmovsd (%rsi), %xmm2
    vmovsd -16(%rbp), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)
    
    # k loop over nj
    xorq %rdi, %rdi          # k = 0
.L2_k:
    cmpq %r13, %rdi
    jge .L2_k_done
    
    # D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    # Load tmp[i*nj+k]
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rdi, %rdx
    leaq (%r8,%rdx,8), %rdx
    vmovsd (%rdx), %xmm4
    # Load C[k*nl+j]
    movq %rdi, %rdx
    imulq %r15, %rdx
    addq %rcx, %rdx
    leaq (%r10,%rdx,8), %rdx
    vmovsd (%rdx), %xmm5
    
    vmulpd %xmm4, %xmm5, %xmm6
    vmovsd (%rsi), %xmm7
    vaddpd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%rsi)
    
    incq %rdi
    jmp .L2_k
.L2_k_done:
    
    incq %rcx
    jmp .L2_inner
.L2_next_i:
    incq %rax
    jmp .L2_outer
.L2_done:

    # Function epilogue
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
