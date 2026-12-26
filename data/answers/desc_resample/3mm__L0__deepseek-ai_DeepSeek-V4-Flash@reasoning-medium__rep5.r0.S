    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save pointer arguments in local stack slots
    movq %r9, -8(%rbp)          # E
    movq 16(%rbp), %rax
    movq %rax, -16(%rbp)        # A
    movq 24(%rbp), %rax
    movq %rax, -24(%rbp)        # B
    movq 32(%rbp), %rax
    movq %rax, -32(%rbp)        # F
    movq 40(%rbp), %rax
    movq %rax, -40(%rbp)        # C
    movq 48(%rbp), %rax
    movq %rax, -48(%rbp)        # D
    movq 56(%rbp), %rax
    movq %rax, -56(%rbp)        # G

    # Save dimensions in callee-saved registers
    movq %rdi, %r12             # ni
    movq %rsi, %r13             # nj
    movq %rdx, %r14             # nk
    movq %rcx, %r15             # nl
    movq %r8, %rbx              # nm

    # ------------------------------------------------------------
    # Compute E = A * B   (ni x nk) * (nk x nj)
    # ------------------------------------------------------------
    movq -16(%rbp), %rsi       # A
    movq -24(%rbp), %rdi       # B
    movq -8(%rbp), %rdx        # E

    xorl %r9d, %r9d            # i = 0
.L1_i:
    cmpq %r12, %r9
    jge .L1_done_i
    xorl %r10d, %r10d          # j = 0
.L1_j:
    cmpq %r13, %r10
    jge .L1_done_j

    # r8 = &E[i][j]
    movq %r9, %rax
    imulq %r13, %rax           # i*nj
    addq %r10, %rax
    leaq (%rdx,%rax,8), %r8

    xorpd %xmm0, %xmm0         # sum = 0

    # A offset = i*nk
    movq %r9, %rax
    imulq %r14, %rax

    # B offset = j
    movq %r10, %rcx

    xorl %r11d, %r11d          # k = 0
.L1_k:
    cmpq %r14, %r11
    jge .L1_done_k

    movsd (%rsi,%rax,8), %xmm1 # A[i*nk + k]
    movsd (%rdi,%rcx,8), %xmm2 # B[k*nj + j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    incq %rax                  # next A element
    addq %r13, %rcx            # add nj for B
    jmp .L1_k
.L1_done_k:
    movsd %xmm0, (%r8)

    incq %r10
    jmp .L1_j
.L1_done_j:
    incq %r9
    jmp .L1_i
.L1_done_i:

    # ------------------------------------------------------------
    # Compute F = C * D   (nj x nm) * (nm x nl)
    # ------------------------------------------------------------
    movq -40(%rbp), %rsi       # C
    movq -48(%rbp), %rdi       # D
    movq -32(%rbp), %rdx       # F

    xorl %r9d, %r9d            # i = 0 (over nj)
.L2_i:
    cmpq %r13, %r9
    jge .L2_done_i
    xorl %r10d, %r10d          # j = 0 (over nl)
.L2_j:
    cmpq %r15, %r10
    jge .L2_done_j

    # r8 = &F[i][j]
    movq %r9, %rax
    imulq %r15, %rax           # i*nl
    addq %r10, %rax
    leaq (%rdx,%rax,8), %r8

    xorpd %xmm0, %xmm0

    # C offset = i*nm
    movq %r9, %rax
    imulq %rbx, %rax

    # D offset = j
    movq %r10, %rcx

    xorl %r11d, %r11d          # k = 0
.L2_k:
    cmpq %rbx, %r11
    jge .L2_done_k

    movsd (%rsi,%rax,8), %xmm1 # C[i*nm + k]
    movsd (%rdi,%rcx,8), %xmm2 # D[k*nl + j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    incq %rax
    addq %r15, %rcx            # add nl for D
    jmp .L2_k
.L2_done_k:
    movsd %xmm0, (%r8)

    incq %r10
    jmp .L2_j
.L2_done_j:
    incq %r9
    jmp .L2_i
.L2_done_i:

    # ------------------------------------------------------------
    # Compute G = E * F   (ni x nj) * (nj x nl)
    # ------------------------------------------------------------
    movq -8(%rbp), %rsi        # E
    movq -32(%rbp), %rdi       # F
    movq -56(%rbp), %rdx       # G

    xorl %r9d, %r9d            # i = 0
.L3_i:
    cmpq %r12, %r9
    jge .L3_done_i
    xorl %r10d, %r10d          # j = 0
.L3_j:
    cmpq %r15, %r10
    jge .L3_done_j

    # r8 = &G[i][j]
    movq %r9, %rax
    imulq %r15, %rax           # i*nl
    addq %r10, %rax
    leaq (%rdx,%rax,8), %r8

    xorpd %xmm0, %xmm0

    # E offset = i*nj
    movq %r9, %rax
    imulq %r13, %rax

    # F offset = j
    movq %r10, %rcx

    xorl %r11d, %r11d          # k = 0
.L3_k:
    cmpq %r13, %r11
    jge .L3_done_k

    movsd (%rsi,%rax,8), %xmm1 # E[i*nj + k]
    movsd (%rdi,%rcx,8), %xmm2 # F[k*nl + j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    incq %rax
    addq %r15, %rcx            # add nl for F
    jmp .L3_k
.L3_done_k:
    movsd %xmm0, (%r8)

    incq %r10
    jmp .L3_j
.L3_done_j:
    incq %r9
    jmp .L3_i
.L3_done_i:

    # Epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm3, .-mm3
