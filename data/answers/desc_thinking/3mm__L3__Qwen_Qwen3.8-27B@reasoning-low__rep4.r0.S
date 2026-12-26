.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $176, %rsp

    # Save callee-saved registers
    movq %rbx, -8(%rbp)
    movq %r12, -16(%rbp)
    movq %r13, -24(%rbp)
    movq %r14, -32(%rbp)
    movq %r15, -40(%rbp)
    movq %r9,  -48(%rbp)
    movq %r10, -56(%rbp)
    movq %r11, -64(%rbp)

    # Save function arguments
    movq %rdi, -72(%rbp)       # ni
    movq %rsi, -80(%rbp)       # nj
    movq %rdx, -88(%rbp)       # nk
    movq %rcx, -96(%rbp)       # nl
    movq %r8,  -104(%rbp)      # nm
    movq %r9,  -112(%rbp)      # E
    movq 16(%rbp), -120(%rbp)  # A
    movq 24(%rbp), -128(%rbp)  # B
    movq 32(%rbp), -136(%rbp)  # F
    movq 40(%rbp), -144(%rbp)  # C
    movq 48(%rbp), -152(%rbp)  # D
    movq 56(%rbp), -160(%rbp)  # G

    # ============ Step 1: E = A * B ============
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{p=0}^{nk-1} A[i][p] * B[p][j]
    # r14=ni, r15=nj, r12=nk, r11=A, r10=B, rbx=E

    movq -72(%rbp), %r14
    movq -80(%rbp), %r15
    movq -88(%rbp), %r12
    movq -120(%rbp), %r11
    movq -128(%rbp), %r10
    movq -112(%rbp), %rbx

    xorl %ecx, %ecx
.s1_i:
    # r13 = &A[i][0]
    movq %rcx, %rax
    imulq %r12, %rax
    salq $3, %rax
    leaq (%r11,%rax), %r13
    # r9 = &E[i][0]
    movq %rcx, %rax
    imulq %r15, %rax
    salq $3, %rax
    leaq (%rbx,%rax), %r9

    xorl %edx, %edx
.s1_j:
    leaq $4(%rdx), %rax
    cmpq %rax, %r15
    jg .s1_j_tail

    vpxorq %ymm0, %ymm0, %ymm0
    movq %r13, %rax
    leaq 0(%r10,%rdx,8), %r8
    xorl %esi, %esi
.s1_p:
    movsd (%rax), %xmm1
    vpbroadcastsd %xmm1, %ymm1
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $8, %rax
    leaq 0(%r8,%r15,8), %r8
    incq %rsi
    cmpq %rsi, %r12
    jl .s1_p
    vmovupd %ymm0, 0(%r9,%rdx,8)
    addq $4, %rdx
    cmpq %rdx, %r15
    jle .s1_j
    jmp .s1_i_next
.s1_j_tail:
    movq %rdx, %rax
.s1_tail:
    cmpq %rax, %r15
    jge .s1_i_next
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r13, %rdi
    leaq 0(%r10,%rax,8), %r8
    xorl %esi, %esi
.s1_tail_p:
    movsd (%rdi), %xmm1
    movsd (%r8), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    addq $8, %rdi
    leaq 0(%r8,%r15,8), %r8
    incq %rsi
    cmpq %rsi, %r12
    jl .s1_tail_p
    movsd %xmm0, 0(%r9,%rax,8)
    incq %rax
    jmp .s1_tail
.s1_i_next:
    incq %rcx
    cmpq %rcx, %r14
    jl .s1_i

    # ============ Step 2: F = C * D ============
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_{m=0}^{nm-1} C[i][m] * D[m][j]
    # r14=nj, r15=nl, r12=nm, r11=C, r10=D, rbx=F

    movq -80(%rbp), %r14
    movq -96(%rbp), %r15
    movq -104(%rbp), %r12
    movq -144(%rbp), %r11
    movq -152(%rbp), %r10
    movq -136(%rbp), %rbx

    xorl %ecx, %ecx
.s2_i:
    movq %rcx, %rax
    imulq %r12, %rax
    salq $3, %rax
    leaq (%r11,%rax), %r13
    movq %rcx, %rax
    imulq %r15, %rax
    salq $3, %rax
    leaq (%rbx,%rax), %r9

    xorl %edx, %edx
.s2_j:
    leaq $4(%rdx), %rax
    cmpq %rax, %r15
    jg .s2_j_tail

    vpxorq %ymm0, %ymm0, %ymm0
    movq %r13, %rax
    leaq 0(%r10,%rdx,8), %r8
    xorl %esi, %esi
.s2_p:
    movsd (%rax), %xmm1
    vpbroadcastsd %xmm1, %ymm1
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $8, %rax
    leaq 0(%r8,%r15,8), %r8
    incq %rsi
    cmpq %rsi, %r12
    jl .s2_p
    vmovupd %ymm0, 0(%r9,%rdx,8)
    addq $4, %rdx
    cmpq %rdx, %r15
    jle .s2_j
    jmp .s2_i_next
.s2_j_tail:
    movq %rdx, %rax
.s2_tail:
    cmpq %rax, %r15
    jge .s2_i_next
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r13, %rdi
    leaq 0(%r10,%rax,8), %r8
    xorl %esi, %esi
.s2_tail_p:
    movsd (%rdi), %xmm1
    movsd (%r8), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    addq $8, %rdi
    leaq 0(%r8,%r15,8), %r8
    incq %rsi
    cmpq %rsi, %r12
    jl .s2_tail_p
    movsd %xmm0, 0(%r9,%rax,8)
    incq %rax
    jmp .s2_tail
.s2_i_next:
    incq %rcx
    cmpq %rcx, %r14
    jl .s2_i

    # ============ Step 3: G = E * F ============
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # r14=ni, r15=nl, r12=nj, r11=E, r10=F, rbx=G

    movq -72(%rbp), %r14
    movq -96(%rbp), %r15
    movq -80(%rbp), %r12
    movq -112(%rbp), %r11
    movq -136(%rbp), %r10
    movq -160(%rbp), %rbx

    xorl %ecx, %ecx
.s3_i:
    movq %rcx, %rax
    imulq %r12, %rax
    salq $3, %rax
    leaq (%r11,%rax), %r13
    movq %rcx, %rax
    imulq %r15, %rax
    salq $3, %rax
    leaq (%rbx,%rax), %r9

    xorl %edx, %edx
.s3_j:
    leaq $4(%rdx), %rax
    cmpq %rax, %r15
    jg .s3_j_tail

    vpxorq %ymm0, %ymm0, %ymm0
    movq %r13, %rax
    leaq 0(%r10,%rdx,8), %r8
    xorl %esi, %esi
.s3_p:
    movsd (%rax), %xmm1
    vpbroadcastsd %xmm1, %ymm1
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $8, %rax
    leaq 0(%r8,%r15,8), %r8
    incq %rsi
    cmpq %rsi, %r12
    jl .s3_p
    vmovupd %ymm0, 0(%r9,%rdx,8)
    addq $4, %rdx
    cmpq %rdx, %r15
    jle .s3_j
    jmp .s3_i_next
.s3_j_tail:
    movq %rdx, %rax
.s3_tail:
    cmpq %rax, %r15
    jge .s3_i_next
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r13, %rdi
    leaq 0(%r10,%rax,8), %r8
    xorl %esi, %esi
.s3_tail_p:
    movsd (%rdi), %xmm1
    movsd (%r8), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    addq $8, %rdi
    leaq 0(%r8,%r15,8), %r8
    incq %rsi
    cmpq %rsi, %r12
    jl .s3_tail_p
    movsd %xmm0, 0(%r9,%rax,8)
    incq %rax
    jmp .s3_tail
.s3_i_next:
    incq %rcx
    cmpq %rcx, %r14
    jl .s3_i

    # Epilogue
    vzeroupper
    movq -8(%rbp), %rbx
    movq -16(%rbp), %r12
    movq -24(%rbp), %r13
    movq -32(%rbp), %r14
    movq -40(%rbp), %r15
    movq -48(%rbp), %r9
    movq -56(%rbp), %r10
    movq -64(%rbp), %r11
    movq %rbp, %rsp
    popq %rbp
    ret

.size mm3, .-mm3
