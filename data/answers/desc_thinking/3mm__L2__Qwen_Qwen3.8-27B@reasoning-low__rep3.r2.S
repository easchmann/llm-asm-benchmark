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
    pushq %rax
    movq %rsp, %rbp
    subq $144, %rsp

    # Save arguments to stack
    movq %rdi, -8(%rbp)       # ni
    movq %rsi, -16(%rbp)      # nj
    movq %rdx, -24(%rbp)      # nk
    movq %rcx, -32(%rbp)      # nl
    movq %r8,  -40(%rbp)      # nm
    movq %r9,  -48(%rbp)      # E
    movq 16(%rbp), %rax       # A
    movq %rax, -56(%rbp)
    movq 24(%rbp), %rax       # B
    movq %rax, -64(%rbp)
    movq 32(%rbp), %rax       # F
    movq %rax, -72(%rbp)
    movq 40(%rbp), %rax       # C
    movq %rax, -80(%rbp)
    movq 48(%rbp), %rax       # D
    movq %rax, -88(%rbp)
    movq 56(%rbp), %rax       # G
    movq %rax, -96(%rbp)

    # Precompute strides (in bytes)
    movq -24(%rbp), %rax      # nk
    salq $3, %rax
    movq %rax, -104(%rbp)     # s_nk = nk * 8

    movq -16(%rbp), %rax      # nj
    salq $3, %rax
    movq %rax, -112(%rbp)     # s_nj = nj * 8

    movq -40(%rbp), %rax      # nm
    salq $3, %rax
    movq %rax, -120(%rbp)     # s_nm = nm * 8

    movq -32(%rbp), %rax      # nl
    salq $3, %rax
    movq %rax, -128(%rbp)     # s_nl = nl * 8

    # ==================================================
    # Multiply 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ==================================================
    movq -8(%rbp), %r10       # ni
    decq %r10
    jl .Lm1_done

.Lm1_i:
    # r10 = i
    movq -56(%rbp), %r13      # r13 = A
    movq -104(%rbp), %rax     # s_nk
    imulq %r10, %rax
    addq %rax, %r13           # r13 = A + i * s_nk

    movq -48(%rbp), %r15      # r15 = E
    movq -112(%rbp), %rax     # s_nj
    imulq %r10, %rax
    addq %rax, %r15           # r15 = E + i * s_nj

    movq -112(%rbp), %rbx     # rbx = s_nj (B col stride)

    movq -16(%rbp), %r11      # nj
    decq %r11
    jl .Lm1_i_done

.Lm1_j:
    movq %r13, %rax           # rax = A row ptr
    movq -64(%rbp), %r14      # r14 = B
    leaq (%r14, %r11, 8), %r14

    xorpd %xmm0, %xmm0
    movq -24(%rbp), %r12      # nk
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

.Lm1_i_done:
    decq %r10
    jge .Lm1_i

.Lm1_done:

    # ==================================================
    # Multiply 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # ==================================================
    movq -16(%rbp), %r10      # nj
    decq %r10
    jl .Lm2_done

.Lm2_i:
    movq -80(%rbp), %r13      # r13 = C
    movq -120(%rbp), %rax     # s_nm
    imulq %r10, %rax
    addq %rax, %r13           # r13 = C + i * s_nm

    movq -72(%rbp), %r15      # r15 = F
    movq -128(%rbp), %rax     # s_nl
    imulq %r10, %rax
    addq %rax, %r15           # r15 = F + i * s_nl

    movq -128(%rbp), %rbx     # rbx = s_nl (D col stride)

    movq -32(%rbp), %r11      # nl
    decq %r11
    jl .Lm2_i_done

.Lm2_j:
    movq %r13, %rax
    movq -88(%rbp), %r14      # r14 = D
    leaq (%r14, %r11, 8), %r14

    xorpd %xmm0, %xmm0
    movq -40(%rbp), %r12      # nm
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

.Lm2_i_done:
    decq %r10
    jge .Lm2_i

.Lm2_done:

    # ==================================================
    # Multiply 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # ==================================================
    movq -8(%rbp), %r10       # ni
    decq %r10
    jl .Lm3_done

.Lm3_i:
    movq -48(%rbp), %r13      # r13 = E
    movq -112(%rbp), %rax     # s_nj
    imulq %r10, %rax
    addq %rax, %r13           # r13 = E + i * s_nj

    movq -96(%rbp), %r15      # r15 = G
    movq -128(%rbp), %rax     # s_nl
    imulq %r10, %rax
    addq %rax, %r15           # r15 = G + i * s_nl

    movq -128(%rbp), %rbx     # rbx = s_nl (F col stride)

    movq -32(%rbp), %r11      # nl
    decq %r11
    jl .Lm3_i_done

.Lm3_j:
    movq %r13, %rax
    movq -72(%rbp), %r14      # r14 = F
    leaq (%r14, %r11, 8), %r14

    xorpd %xmm0, %xmm0
    movq -16(%rbp), %r12      # nj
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

.Lm3_i_done:
    decq %r10
    jge .Lm3_i

.Lm3_done:

    # Epilogue
    addq $144, %rsp
    popq %rax
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

    .size mm3, .-mm3
