.globl mm2
.type mm2, @function
.text
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $48, %rsp

    # Save arguments
    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl
    movsd %xmm0, %xmm2   # alpha
    movsd %xmm1, %xmm3   # beta
    movq %r8, %rbx       # tmp
    movq %r9, %r10       # A

    # Save stack-passed pointers B, C, D below saved registers
    movq 16(%rbp), %rax
    movq %rax, -48(%rbp) # B
    movq 24(%rbp), %rax
    movq %rax, -56(%rbp) # C
    movq 32(%rbp), %rax
    movq %rax, -64(%rbp) # D

    # ---- First loop: tmp = alpha * A * B ----
    xorq %r8, %r8        # i = 0
.L1_outer:
    cmpq %r12, %r8
    jge .L1_outer_end

    # rdi = &tmp[i][0]
    movq %r8, %rax
    imulq %r13, %rax     # i*nj
    leaq (%rbx,%rax,8), %rdi

    # rsi = &A[i][0]
    movq %r8, %rax
    imulq %r14, %rax     # i*nk
    leaq (%r10,%rax,8), %rsi

    xorq %r9, %r9        # j = 0
.L1_inner_j:
    cmpq %r13, %r9
    jge .L1_inner_j_end

    vxorpd %xmm4, %xmm4, %xmm4   # sum = 0.0

    xorq %r11, %r11      # k = 0
.L1_k:
    cmpq %r14, %r11
    jge .L1_k_end

    # A[i][k]
    vmovsd (%rsi,%r11,8), %xmm5

    # B[k][j] = *(B + (k*nj + j)*8)
    movq -48(%rbp), %rax
    movq %r11, %rcx
    imulq %r13, %rcx     # k*nj
    addq %r9, %rcx       # k*nj + j
    vmovsd (%rax,%rcx,8), %xmm6

    # sum += alpha * A[i][k] * B[k][j]
    vmulsd %xmm2, %xmm5, %xmm7   # alpha * A
    vmulsd %xmm6, %xmm7, %xmm7   # alpha * A * B
    vaddsd %xmm7, %xmm4, %xmm4

    incq %r11
    jmp .L1_k
.L1_k_end:

    vmovsd %xmm4, (%rdi,%r9,8)   # tmp[i][j] = sum
    incq %r9
    jmp .L1_inner_j
.L1_inner_j_end:
    incq %r8
    jmp .L1_outer
.L1_outer_end:

    # ---- Second loop: D = beta * D + tmp * C ----
    xorq %r8, %r8        # i = 0
.L2_outer:
    cmpq %r12, %r8
    jge .L2_outer_end

    # rsi = &D[i][0]
    movq -64(%rbp), %rax
    movq %r8, %rdx
    imulq %r15, %rdx     # i*nl
    leaq (%rax,%rdx,8), %rsi

    # rdi = &tmp[i][0]
    movq %r8, %rdx
    imulq %r13, %rdx     # i*nj
    leaq (%rbx,%rdx,8), %rdi

    xorq %r9, %r9        # j = 0
.L2_inner_j:
    cmpq %r15, %r9
    jge .L2_inner_j_end

    # D[i][j] *= beta
    vmovsd (%rsi,%r9,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4

    xorq %rcx, %rcx      # k = 0
.L2_k:
    cmpq %r13, %rcx
    jge .L2_k_end

    # tmp[i][k]
    vmovsd (%rdi,%rcx,8), %xmm5

    # C[k][j] = *(C + (k*nl + j)*8)
    movq -56(%rbp), %rax
    movq %rcx, %rdx
    imulq %r15, %rdx     # k*nl
    addq %r9, %rdx       # k*nl + j
    vmovsd (%rax,%rdx,8), %xmm6

    # sum += tmp[i][k] * C[k][j]
    vmulsd %xmm5, %xmm6, %xmm7
    vaddsd %xmm7, %xmm4, %xmm4

    incq %rcx
    jmp .L2_k
.L2_k_end:

    vmovsd %xmm4, (%rsi,%r9,8)   # D[i][j] = final
    incq %r9
    jmp .L2_inner_j
.L2_inner_j_end:
    incq %r8
    jmp .L2_outer
.L2_outer_end:

    # Epilogue
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
