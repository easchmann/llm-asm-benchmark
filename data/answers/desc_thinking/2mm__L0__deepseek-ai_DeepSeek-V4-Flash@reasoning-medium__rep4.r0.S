    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Store dimensions and pointers in callee-saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8, %rbx           # tmp
    movq %r9, %rbp           # A

    # Load B, C, D from stack (after six pushes, offsets 56, 64, 72)
    movq 56(%rsp), %rdi      # B
    movq 64(%rsp), %rsi      # C
    movq 72(%rsp), %rdx      # D

    # alpha in xmm0, beta in xmm1

    # ========== First phase: tmp = alpha * A * B ==========
    xorq %r8, %r8            # i = 0
L1_i:
    cmpq %r12, %r8
    jge L1_i_end

    # r11 = &A[i][0]
    movq %rbp, %r11
    movq %r8, %rax
    imulq %r14, %rax         # i * nk
    shlq $3, %rax            # * 8
    addq %rax, %r11

    xorq %r9, %r9            # j = 0
L1_j:
    cmpq %r13, %r9
    jge L1_j_end

    # sum = 0.0
    vxorpd %xmm2, %xmm2, %xmm2

    xorq %r10, %r10          # k = 0
L1_k:
    cmpq %r14, %r10
    jge L1_k_end

    # load A[i][k]
    movq %r11, %rax
    leaq (%rax,%r10,8), %rax
    vmovsd (%rax), %xmm3

    # load B[k][j]
    movq %r10, %rax
    imulq %r13, %rax         # k * nj
    addq %r9, %rax
    shlq $3, %rax
    addq %rdi, %rax
    vmovsd (%rax), %xmm4

    # sum += alpha * A[i][k] * B[k][j]
    vmulsd %xmm0, %xmm3, %xmm3
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    incq %r10
    jmp L1_k
L1_k_end:

    # tmp[i][j] = sum
    movq %r8, %rax
    imulq %r13, %rax         # i * nj
    addq %r9, %rax
    shlq $3, %rax
    addq %rbx, %rax
    vmovsd %xmm2, (%rax)

    incq %r9
    jmp L1_j
L1_j_end:
    incq %r8
    jmp L1_i
L1_i_end:

    # ========== Second phase: D = beta * D + tmp * C ==========
    xorq %r8, %r8            # i = 0
L2_i:
    cmpq %r12, %r8
    jge L2_i_end

    xorq %r9, %r9            # j = 0
L2_j:
    cmpq %r15, %r9
    jge L2_j_end

    # r11 = &D[i][j]
    movq %r8, %rax
    imulq %r15, %rax         # i * nl
    addq %r9, %rax
    shlq $3, %rax
    addq %rdx, %rax
    movq %rax, %r11

    # D[i][j] *= beta
    vmovsd (%r11), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r11)

    xorq %r10, %r10          # k = 0
L2_k:
    cmpq %r13, %r10
    jge L2_k_end

    # load tmp[i][k]
    movq %r8, %rax
    imulq %r13, %rax         # i * nj
    addq %r10, %rax
    shlq $3, %rax
    addq %rbx, %rax
    vmovsd (%rax), %xmm3

    # load C[k][j]
    movq %r10, %rax
    imulq %r15, %rax         # k * nl
    addq %r9, %rax
    shlq $3, %rax
    addq %rsi, %rax
    vmovsd (%rax), %xmm4

    # D[i][j] += tmp[i][k] * C[k][j]
    vmulsd %xmm3, %xmm4, %xmm3
    vmovsd (%r11), %xmm2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r11)

    incq %r10
    jmp L2_k
L2_k_end:
    incq %r9
    jmp L2_j
L2_j_end:
    incq %r8
    jmp L2_i
L2_i_end:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2
