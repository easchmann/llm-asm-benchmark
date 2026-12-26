    .section .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx
    pushq %r11
    pushq %r10
    movq %rsp, %rbp
    subq $128, %rsp

    # System V: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack args: [rbp+72]=A, [rbp+80]=B, [rbp+88]=F,
    #             [rbp+96]=C, [rbp+104]=D, [rbp+112]=G
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movq %rcx, -32(%rbp)
    movq %r8,  -40(%rbp)
    movq %r9,  -48(%rbp)
    movq 72(%rbp), %rax
    movq %rax, -56(%rbp)
    movq 80(%rbp), %rax
    movq %rax, -64(%rbp)
    movq 88(%rbp), %rax
    movq %rax, -72(%rbp)
    movq 96(%rbp), %rax
    movq %rax, -80(%rbp)
    movq 104(%rbp), %rax
    movq %rax, -88(%rbp)
    movq 112(%rbp), %rax
    movq %rax, -96(%rbp)

    # Precompute row strides in bytes
    movq -24(%rbp), %rax
    salq $3, %rax
    movq %rax, -104(%rbp)     # sA = nk*8

    movq -16(%rbp), %rax
    salq $3, %rax
    movq %rax, -112(%rbp)     # sB = nj*8

    movq -40(%rbp), %rax
    salq $3, %rax
    movq %rax, -120(%rbp)     # sC = nm*8

    movq -32(%rbp), %rax
    salq $3, %rax
    movq %rax, -128(%rbp)     # sD = nl*8

    # ==========================================================
    # Multiply 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ==========================================================
    movq -8(%rbp), %r10
    decq %r10
    jl .Lm1_done

.Lm1_i:
    movq -56(%rbp), %r13
    movq -104(%rbp), %rax
    imulq %r10, %rax
    addq %rax, %r13           # r13 = A + i*sA

    movq -48(%rbp), %r15
    movq -112(%rbp), %rax
    imulq %r10, %rax
    addq %rax, %r15           # r15 = E + i*sB (nj*8)

    movq -16(%rbp), %r11
    decq %r11
    jl .Lm1_i_done

.Lm1_j:
    movq -64(%rbp), %r14
    leaq (%r14, %r11, 8), %r14  # r14 = B + j*8

    movq %r13, %rax           # rax = A row pointer
    movq -112(%rbp), %rbx     # rbx = sB = nj*8 (B row stride)

    xorpd %xmm0, %xmm0

    movq -24(%rbp), %r12
    decq %r12
    jl .Lm1_store

.Lm1_k:
    movsd (%rax), %xmm1
    movsd (%r14), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    addq %rbx, %r14
    decq %r12
    jge .Lm1_k

.Lm1_store:
    movsd %xmm0, (%r15)
    addq $8, %r15
    decq %r11
    jge .Lm1_j

.Lm1_i_done:
    decq %r10
    jge .Lm1_i

.Lm1_done:

    # ==========================================================
    # Multiply 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # ==========================================================
    movq -16(%rbp), %r10
    decq %r10
    jl .Lm2_done

.Lm2_i:
    movq -80(%rbp), %r13
    movq -120(%rbp), %rax
    imulq %r10, %rax
    addq %rax, %r13           # r13 = C + i*sC

    movq -72(%rbp), %r15
    movq -128(%rbp), %rax
    imulq %r10, %rax
    addq %rax, %r15           # r15 = F + i*sD

    movq -32(%rbp), %r11
    decq %r11
    jl .Lm2_i_done

.Lm2_j:
    movq -88(%rbp), %r14
    leaq (%r14, %r11, 8), %r14  # r14 = D + j*8

    movq %r13, %rax           # rax = C row pointer
    movq -128(%rbp), %rbx     # rbx = sD = nl*8 (D row stride)

    xorpd %xmm0, %xmm0

    movq -40(%rbp), %r12
    decq %r12
    jl .Lm2_store

.Lm2_k:
    movsd (%rax), %xmm1
    movsd (%r14), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    addq %rbx, %r14
    decq %r12
    jge .Lm2_k

.Lm2_store:
    movsd %xmm0, (%r15)
    addq $8, %r15
    decq %r11
    jge .Lm2_j

.Lm2_i_done:
    decq %r10
    jge .Lm2_i

.Lm2_done:

    # ==========================================================
    # Multiply 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # ==========================================================
    movq -8(%rbp), %r10
    decq %r10
    jl .Lm3_done

.Lm3_i:
    movq -48(%rbp), %r13
    movq -112(%rbp), %rax
    imulq %r10, %rax
    addq %rax, %r13           # r13 = E + i*sB (nj*8)

    movq -96(%rbp), %r15
    movq -128(%rbp), %rax
    imulq %r10, %rax
    addq %rax, %r15           # r15 = G + i*sD

    movq -32(%rbp), %r11
    decq %r11
    jl .Lm3_i_done

.Lm3_j:
    movq -72(%rbp), %r14
    leaq (%r14, %r11, 8), %r14  # r14 = F + j*8

    movq %r13, %rax           # rax = E row pointer
    movq -128(%rbp), %rbx     # rbx = sD = nl*8 (F row stride)

    xorpd %xmm0, %xmm0

    movq -16(%rbp), %r12
    decq %r12
    jl .Lm3_store

.Lm3_k:
    movsd (%rax), %xmm1
    movsd (%r14), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    addq %rbx, %r14
    decq %r12
    jge .Lm3_k

.Lm3_store:
    movsd %xmm0, (%r15)
    addq $8, %r15
    decq %r11
    jge .Lm3_j

.Lm3_i_done:
    decq %r10
    jge .Lm3_i

.Lm3_done:

    # Epilogue
    addq $128, %rsp
    popq %r10
    popq %r11
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

    .size mm3, .-mm3
