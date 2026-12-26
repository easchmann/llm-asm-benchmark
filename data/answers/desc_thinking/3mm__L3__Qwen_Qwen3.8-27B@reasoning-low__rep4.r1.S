.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $96, %rsp

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save all arguments to stack frame
    movq %rdi, -64(%rbp)      # ni
    movq %rsi, -72(%rbp)      # nj
    movq %rdx, -80(%rbp)      # nk
    movq %rcx, -88(%rbp)      # nl
    movq %r8,  -96(%rbp)      # nm
    movq %r9,  -8(%rbp)       # E
    movq 8(%rbp),  -16(%rbp)  # A
    movq 16(%rbp), -24(%rbp)  # B
    movq 24(%rbp), -32(%rbp)  # F
    movq 32(%rbp), -40(%rbp)  # C
    movq 40(%rbp), -48(%rbp)  # D
    movq 48(%rbp), -56(%rbp)  # G

    # ===== Step 1: E = A * B =====
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{p=0}^{nk-1} A[i][p] * B[p][j]
    movq -64(%rbp), %r14      # r14 = ni (rows)
    movq -72(%rbp), %r15      # r15 = nj (cols)
    movq -80(%rbp), %r12      # r12 = nk (k)
    movq -16(%rbp), %r11      # r11 = A
    movq -24(%rbp), %r10      # r10 = B
    movq -8(%rbp),  %rbx      # rbx = E

    xorl %ecx, %ecx
.s1_i:
    # r9 = &A[i][0], r8 = &E[i][0]
    movq %rcx, %rax
    imulq %r12, %rax
    salq $3, %rax
    leaq (%r11,%rax), %r9
    movq %rcx, %rax
    imulq %r15, %rax
    salq $3, %rax
    leaq (%rbx,%rax), %r8

    xorl %edx, %edx
.s1_j:
    xorpd %xmm0, %xmm0
    movq %r9, %rax
    leaq (%r10,%rdx,8), %r13
    xorl %esi, %esi
.s1_p:
    movsd (%rax), %xmm1
    addq $8, %rax
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    leaq (%r13,%r15,8), %r13
    incq %rsi
    cmpq %rsi, %r12
    jl .s1_p
    movsd %xmm0, (%r8,%rdx,8)
    incq %rdx
    cmpq %rdx, %r15
    jl .s1_j

    incq %rcx
    cmpq %rcx, %r14
    jl .s1_i

    # ===== Step 2: F = C * D =====
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_{m=0}^{nm-1} C[i][m] * D[m][j]
    movq -72(%rbp), %r14      # r14 = nj (rows)
    movq -88(%rbp), %r15      # r15 = nl (cols)
    movq -96(%rbp), %r12      # r12 = nm (k)
    movq -40(%rbp), %r11      # r11 = C
    movq -48(%rbp), %r10      # r10 = D
    movq -32(%rbp), %rbx      # rbx = F

    xorl %ecx, %ecx
.s2_i:
    movq %rcx, %rax
    imulq %r12, %rax
    salq $3, %rax
    leaq (%r11,%rax), %r9
    movq %rcx, %rax
    imulq %r15, %rax
    salq $3, %rax
    leaq (%rbx,%rax), %r8

    xorl %edx, %edx
.s2_j:
    xorpd %xmm0, %xmm0
    movq %r9, %rax
    leaq (%r10,%rdx,8), %r13
    xorl %esi, %esi
.s2_p:
    movsd (%rax), %xmm1
    addq $8, %rax
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    leaq (%r13,%r15,8), %r13
    incq %rsi
    cmpq %rsi, %r12
    jl .s2_p
    movsd %xmm0, (%r8,%rdx,8)
    incq %rdx
    cmpq %rdx, %r15
    jl .s2_j

    incq %rcx
    cmpq %rcx, %r14
    jl .s2_i

    # ===== Step 3: G = E * F =====
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    movq -64(%rbp), %r14      # r14 = ni (rows)
    movq -88(%rbp), %r15      # r15 = nl (cols)
    movq -72(%rbp), %r12      # r12 = nj (k)
    movq -8(%rbp),  %r11      # r11 = E
    movq -32(%rbp), %r10      # r10 = F
    movq -56(%rbp), %rbx      # rbx = G

    xorl %ecx, %ecx
.s3_i:
    movq %rcx, %rax
    imulq %r12, %rax
    salq $3, %rax
    leaq (%r11,%rax), %r9
    movq %rcx, %rax
    imulq %r15, %rax
    salq $3, %rax
    leaq (%rbx,%rax), %r8

    xorl %edx, %edx
.s3_j:
    xorpd %xmm0, %xmm0
    movq %r9, %rax
    leaq (%r10,%rdx,8), %r13
    xorl %esi, %esi
.s3_p:
    movsd (%rax), %xmm1
    addq $8, %rax
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    leaq (%r13,%r15,8), %r13
    incq %rsi
    cmpq %rsi, %r12
    jl .s3_p
    movsd %xmm0, (%r8,%rdx,8)
    incq %rdx
    cmpq %rdx, %r15
    jl .s3_j

    incq %rcx
    cmpq %rcx, %r14
    jl .s3_i

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret

.size mm3, .-mm3
