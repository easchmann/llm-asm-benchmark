.text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack layout (from rbp):
    # 8(%rbp)   = return address
    # 16(%rbp)  = B
    # 24(%rbp)  = C
    # 32(%rbp)  = D
    # -8(%rbp)  = ni
    # -16(%rbp) = nj
    # -24(%rbp) = nk
    # -32(%rbp) = nl
    # -40(%rbp) = tmp
    # -48(%rbp) = A
    # -56(%rbp) = (unused, keep aligned)
    # -64(%rbp) = (unused)
    # -72(%rbp) = (unused)

    subq $48, %rsp  # 6 * 8 bytes of local space + alignment

    # Save arguments
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movq %rcx, -32(%rbp)
    movsd %xmm0, -80(%rbp)   # alpha
    movsd %xmm1, -88(%rbp)   # beta
    movq %r8, -96(%rbp)      # tmp
    movq %r9, -104(%rbp)     # A
    movq 16(%rbp), -112(%rbp) # B
    movq 24(%rbp), -120(%rbp) # C
    movq 32(%rbp), -128(%rbp) # D

    # Load into callee-saved registers for convenience
    movq -96(%rbp), %r12     # tmp
    movq -104(%rbp), %r13    # A
    movq -112(%rbp), %r14    # B
    movq -120(%rbp), %r15    # C
    # D will be loaded from stack as needed
    # ni, nj, nk, nl from stack

    # Load alpha, beta into xmm7, xmm6
    movsd -80(%rbp), %xmm7   # alpha
    movsd -88(%rbp), %xmm6   # beta

    # ============================================================
    # Part 1: tmp = alpha * A * B
    # tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
    # ============================================================

    xorq %rax, %rax          # i = 0
.L1_i:
    movq -8(%rbp), %rcx      # ni
    cmpq %rax, %rcx
    jge .L1_i_end

    # A_row = A + i * nk
    movq -24(%rbp), %rcx     # nk
    imulq %rax, %rcx         # i * nk
    leaq (%r13, %rcx, 8), %rbx  # rbx = &A[i][0]

    # tmp_row = tmp + i * nj
    movq -16(%rbp), %rcx     # nj
    imulq %rax, %rcx         # i * nj
    leaq (%r12, %rcx, 8), %rcx  # rcx = &tmp[i][0]

    xorq %rdx, %rdx          # j = 0
.L1_j:
    movq -16(%rbp), %r11     # nj
    cmpq %rdx, %r11
    jge .L1_j_end

    xorpd %xmm0, %xmm0       # acc = 0

    xorq %rsi, %rsi          # k = 0
.L1_k:
    movq -24(%rbp), %r11     # nk
    cmpq %rsi, %r11
    jge .L1_k_end

    # A[i][k]
    leaq (%rbx, %rsi, 8), %r8
    movsd (%r8), %xmm1

    # B[k][j] = B + k*nj + j
    movq -16(%rbp), %r8      # nj
    imulq %rsi, %r8          # k * nj
    leaq (%r8, %rdx), %r8    # k*nj + j
    leaq (%r14, %r8, 8), %r8 # B + (k*nj+j)*8
    movsd (%r8), %xmm2

    # acc += alpha * A[i][k] * B[k][j]
    mulsd %xmm1, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0

    incq %rsi
    jmp .L1_k
.L1_k_end:

    # Store tmp[i][j]
    leaq (%rcx, %rdx, 8), %rdi
    movsd %xmm0, (%rdi)

    incq %rdx
    jmp .L1_j
.L1_j_end:

    incq %rax
    jmp .L1_i
.L1_i_end:

    # ============================================================
    # Part 2: D = beta * D + tmp * C
    # D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # ============================================================

    xorq %rax, %rax          # i = 0
.L2_i:
    movq -8(%rbp), %rcx      # ni
    cmpq %rax, %rcx
    jge .L2_i_end

    # tmp_row = tmp + i * nj
    movq -16(%rbp), %rcx     # nj
    imulq %rax, %rcx
    leaq (%r12, %rcx, 8), %rcx  # rcx = &tmp[i][0]

    # D_row = D + i * nl
    movq -128(%rbp), %rdi    # D pointer
    movq -32(%rbp), %r8      # nl
    imulq %rax, %r8          # i * nl
    leaq (%rdi, %r8, 8), %rdi  # rdi = &D[i][0]

    xorq %rdx, %rdx          # j = 0
.L2_j:
    movq -32(%rbp), %r11     # nl
    cmpq %rdx, %r11
    jge .L2_j_end

    # Load D[i][j] and multiply by beta
    leaq (%rdi, %rdx, 8), %r8
    movsd (%r8), %xmm0
    mulsd %xmm6, %xmm0       # xmm0 = beta * D[i][j]

    xorq %rsi, %rsi          # k = 0
.L2_k:
    movq -16(%rbp), %r11     # nj
    cmpq %rsi, %r11
    jge .L2_k_end

    # tmp[i][k]
    leaq (%rcx, %rsi, 8), %r8
    movsd (%r8), %xmm1

    # C[k][j] = C + k*nl + j
    movq -32(%rbp), %r8      # nl
    imulq %rsi, %r8          # k * nl
    leaq (%r8, %rdx), %r8    # k*nl + j
    leaq (%r15, %r8, 8), %r8 # C + (k*nl+j)*8
    movsd (%r8), %xmm2

    # acc += tmp[i][k] * C[k][j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rsi
    jmp .L2_k
.L2_k_end:

    # Store D[i][j]
    leaq (%rdi, %rdx, 8), %r8
    movsd %xmm0, (%r8)

    incq %rdx
    jmp .L2_j
.L2_j_end:

    incq %rax
    jmp .L2_i
.L2_i_end:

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
