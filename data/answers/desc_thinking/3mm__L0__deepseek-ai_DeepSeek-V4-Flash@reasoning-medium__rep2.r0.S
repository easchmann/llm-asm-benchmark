    .text
    .globl mm3
    .type mm3, @function

mm3:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Store arguments (first 6) in local stack area
    movq %rdi, 0(%rsp)   # ni
    movq %rsi, 8(%rsp)   # nj
    movq %rdx, 16(%rsp)  # nk
    movq %rcx, 24(%rsp)  # nl
    movq %r8, 32(%rsp)   # nm
    movq %r9, 40(%rsp)   # E

    # Load the remaining pointer arguments from stack
    movq 120(%rsp), %rax
    movq %rax, 48(%rsp)  # A
    movq 128(%rsp), %rax
    movq %rax, 56(%rsp)  # B
    movq 136(%rsp), %rax
    movq %rax, 64(%rsp)  # F
    movq 144(%rsp), %rax
    movq %rax, 72(%rsp)  # C
    movq 152(%rsp), %rax
    movq %rax, 80(%rsp)  # D
    movq 160(%rsp), %rax
    movq %rax, 88(%rsp)  # G

    # Load size registers
    movq 0(%rsp), %r12   # ni
    movq 8(%rsp), %r13   # nj
    movq 16(%rsp), %r14  # nk
    movq 24(%rsp), %r15  # nl
    movq 32(%rsp), %rbx  # nm
    movq 40(%rsp), %rbp  # E

    # Load pointers for first multiplication
    movq 48(%rsp), %rdi  # A
    movq 56(%rsp), %rsi  # B

    # ------------------------------------------------------------------
    #  E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # ------------------------------------------------------------------
    xorq %r10, %r10          # i = 0
.L1_i:
    cmpq %r12, %r10
    jge .L1_i_end

    xorq %r11, %r11          # j = 0
.L1_j:
    cmpq %r13, %r11
    jge .L1_j_end

    xorpd %xmm2, %xmm2       # accumulator = 0
    xorq %rax, %rax          # k = 0

.L1_k:
    cmpq %r14, %rax
    jge .L1_k_end

    # addrA = A + (i*nk + k)*8
    movq %r10, %r9
    imulq %r14, %r9
    addq %rax, %r9
    leaq (%rdi,%r9,8), %r9

    # addrB = B + (k*nj + j)*8
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    leaq (%rsi,%rdx,8), %rdx

    movsd (%r9), %xmm0
    movsd (%rdx), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2

    incq %rax
    jmp .L1_k
.L1_k_end:

    # E[i][j] = accumulator
    # addrE = E + (i*nj + j)*8
    movq %r10, %r9
    imulq %r13, %r9
    addq %r11, %r9
    leaq (%rbp,%r9,8), %r9
    movsd %xmm2, (%r9)

    incq %r11
    jmp .L1_j
.L1_j_end:
    incq %r10
    jmp .L1_i
.L1_i_end:

    # ------------------------------------------------------------------
    #  F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # ------------------------------------------------------------------
    movq 64(%rsp), %rdx     # F
    movq 72(%rsp), %rcx     # C
    movq 80(%rsp), %r8      # D

    xorq %r10, %r10          # i = 0
.L2_i:
    cmpq %r13, %r10          # i < nj
    jge .L2_i_end

    xorq %r11, %r11          # j = 0
.L2_j:
    cmpq %r15, %r11
    jge .L2_j_end

    xorpd %xmm2, %xmm2
    xorq %rax, %rax          # k = 0

.L2_k:
    cmpq %rbx, %rax          # k < nm
    jge .L2_k_end

    # addrC = C + (i*nm + k)*8
    movq %r10, %rdi
    imulq %rbx, %rdi
    addq %rax, %rdi
    leaq (%rcx,%rdi,8), %rdi

    # addrD = D + (k*nl + j)*8
    movq %rax, %rsi
    imulq %r15, %rsi
    addq %r11, %rsi
    leaq (%r8,%rsi,8), %rsi

    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2

    incq %rax
    jmp .L2_k
.L2_k_end:

    # F[i][j] = accumulator
    # addrF = F + (i*nl + j)*8
    movq %r10, %rdi
    imulq %r15, %rdi
    addq %r11, %rdi
    leaq (%rdx,%rdi,8), %rdi
    movsd %xmm2, (%rdi)

    incq %r11
    jmp .L2_j
.L2_j_end:
    incq %r10
    jmp .L2_i
.L2_i_end:

    # ------------------------------------------------------------------
    #  G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # ------------------------------------------------------------------
    movq 88(%rsp), %r9      # G

    xorq %r10, %r10          # i = 0
.L3_i:
    cmpq %r12, %r10
    jge .L3_i_end

    xorq %r11, %r11          # j = 0
.L3_j:
    cmpq %r15, %r11
    jge .L3_j_end

    xorpd %xmm2, %xmm2
    xorq %rax, %rax          # k = 0

.L3_k:
    cmpq %r13, %rax          # k < nj
    jge .L3_k_end

    # addrE = E + (i*nj + k)*8
    movq %r10, %rcx
    imulq %r13, %rcx
    addq %rax, %rcx
    leaq (%rbp,%rcx,8), %rcx

    # addrF = F + (k*nl + j)*8
    movq %rax, %r8
    imulq %r15, %r8
    addq %r11, %r8
    leaq (%rdx,%r8,8), %r8

    movsd (%rcx), %xmm0
    movsd (%r8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2

    incq %rax
    jmp .L3_k
.L3_k_end:

    # G[i][j] = accumulator
    # addrG = G + (i*nl + j)*8
    movq %r10, %rcx
    imulq %r15, %rcx
    addq %r11, %rcx
    leaq (%r9,%rcx,8), %rcx
    movsd %xmm2, (%rcx)

    incq %r11
    jmp .L3_j
.L3_j_end:
    incq %r10
    jmp .L3_i
.L3_i_end:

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
