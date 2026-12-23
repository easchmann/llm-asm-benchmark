.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $136, %rsp

    # Save register arguments to our frame
    movq %rdi, -8(%rbp)       # ni
    movq %rsi, -16(%rbp)      # nj
    movq %rdx, -24(%rbp)      # nk
    movq %rcx, -32(%rbp)      # nl
    movq %r8,  -40(%rbp)      # nm
    movq %r9,  -48(%rbp)      # E

    # Save stack arguments
    movq 8(%rbp), %rax
    movq %rax, -56(%rbp)      # A
    movq 16(%rbp), %rax
    movq %rax, -64(%rbp)      # B
    movq 24(%rbp), %rax
    movq %rax, -72(%rbp)      # F
    movq 32(%rbp), %rax
    movq %rax, -80(%rbp)      # C
    movq 40(%rbp), %rax
    movq %rax, -88(%rbp)      # D
    movq 48(%rbp), %rax
    movq %rax, -96(%rbp)      # G

    # Save callee-saved registers (in separate slots beyond arguments)
    movq %rbx, -104(%rbp)
    movq %r12, -112(%rbp)
    movq %r13, -120(%rbp)
    movq %r14, -128(%rbp)
    movq %r15, -136(%rbp)

    # ===== Step 1: E = A * B =====
    # A: ni x nk, B: nk x nj, E: ni x nj
    movq -8(%rbp),  %r14      # r14 = ni
    movq -16(%rbp), %r15      # r15 = nj
    movq -24(%rbp), %r12      # r12 = nk
    movq -56(%rbp), %r11      # r11 = A
    movq -64(%rbp), %r10      # r10 = B
    movq -48(%rbp), %rbx      # rbx = E

    xorl %ecx, %ecx
.s1_i:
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
    movq -16(%rbp), %r14      # r14 = nj
    movq -32(%rbp), %r15      # r15 = nl
    movq -40(%rbp), %r12      # r12 = nm
    movq -80(%rbp), %r11      # r11 = C
    movq -88(%rbp), %r10      # r10 = D
    movq -72(%rbp), %rbx      # rbx = F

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
    movq -8(%rbp),  %r14      # r14 = ni
    movq -32(%rbp), %r15      # r15 = nl
    movq -16(%rbp), %r12      # r12 = nj
    movq -48(%rbp), %r11      # r11 = E
    movq -72(%rbp), %r10      # r10 = F
    movq -96(%rbp), %rbx      # rbx = G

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
    movq -104(%rbp), %rbx
    movq -112(%rbp), %r12
    movq -120(%rbp), %r13
    movq -128(%rbp), %r14
    movq -136(%rbp), %r15
    movq %rbp, %rsp
    popq %rbp
    ret

.size mm3, .-mm3
