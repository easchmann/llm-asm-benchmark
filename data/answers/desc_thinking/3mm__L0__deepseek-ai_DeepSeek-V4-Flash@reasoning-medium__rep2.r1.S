    .text
    .globl mm3
    .type mm3, @function

mm3:
    # Save callee-saved registers we will use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Store sizes in callee-saved registers (they remain constant throughout)
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    movq %r8,  %rbx    # nm
    movq %r9,  %rbp    # E

    # Load A and B for the first multiplication
    movq 56(%rsp), %rdi   # A
    movq 64(%rsp), %rsi   # B

    # ------------------------------------------------------------------
    #  E = A * B    (ni x nj) = (ni x nk) * (nk x nj)
    # ------------------------------------------------------------------
    xorq %r9, %r9          # i = 0
.L1_i:
    cmpq %r12, %r9
    jge  .L1_i_end

    xorq %r10, %r10        # j = 0
.L1_j:
    cmpq %r13, %r10
    jge  .L1_j_end

    xorpd %xmm2, %xmm2     # accumulator = 0
    xorq %r11, %r11        # k = 0

.L1_k:
    cmpq %r14, %r11
    jge  .L1_k_end

    # addrA = A + (i*nk + k)*8
    movq %r9, %rax
    imulq %r14, %rax
    addq %r11, %rax
    leaq (%rdi,%rax,8), %rax
    movsd (%rax), %xmm0

    # addrB = B + (k*nj + j)*8
    movq %r11, %rcx
    imulq %r13, %rcx
    addq %r10, %rcx
    leaq (%rsi,%rcx,8), %rcx
    movsd (%rcx), %xmm1

    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2

    incq %r11
    jmp  .L1_k
.L1_k_end:

    # E[i*nj + j] = acc
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    leaq (%rbp,%rax,8), %rax
    movsd %xmm2, (%rax)

    incq %r10
    jmp  .L1_j
.L1_j_end:
    incq %r9
    jmp  .L1_i
.L1_i_end:

    # ------------------------------------------------------------------
    #  F = C * D    (nj x nl) = (nj x nm) * (nm x nl)
    # ------------------------------------------------------------------
    # Load C, D, F
    movq 72(%rsp), %rdx    # F
    movq 80(%rsp), %rcx    # C
    movq 88(%rsp), %r8     # D

    xorq %r9, %r9          # i = 0
.L2_i:
    cmpq %r13, %r9         # i < nj
    jge  .L2_i_end

    xorq %r10, %r10        # j = 0
.L2_j:
    cmpq %r15, %r10        # j < nl
    jge  .L2_j_end

    xorpd %xmm2, %xmm2     # accumulator = 0
    xorq %r11, %r11        # k = 0

.L2_k:
    cmpq %rbx, %r11        # k < nm
    jge  .L2_k_end

    # addrC = C + (i*nm + k)*8
    movq %r9, %rax
    imulq %rbx, %rax
    addq %r11, %rax
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm0

    # addrD = D + (k*nl + j)*8
    movq %r11, %rsi
    imulq %r15, %rsi
    addq %r10, %rsi
    leaq (%r8,%rsi,8), %rsi
    movsd (%rsi), %xmm1

    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2

    incq %r11
    jmp  .L2_k
.L2_k_end:

    # F[i*nl + j] = acc
    movq %r9, %rax
    imulq %r15, %rax
    addq %r10, %rax
    leaq (%rdx,%rax,8), %rax
    movsd %xmm2, (%rax)

    incq %r10
    jmp  .L2_j
.L2_j_end:
    incq %r9
    jmp  .L2_i
.L2_i_end:

    # ------------------------------------------------------------------
    #  G = E * F    (ni x nl) = (ni x nj) * (nj x nl)
    # ------------------------------------------------------------------
    # Load G
    movq 96(%rsp), %r9     # G

    xorq %r10, %r10        # i = 0
.L3_i:
    cmpq %r12, %r10        # i < ni
    jge  .L3_i_end

    xorq %r11, %r11        # j = 0
.L3_j:
    cmpq %r15, %r11        # j < nl
    jge  .L3_j_end

    xorpd %xmm2, %xmm2     # accumulator = 0
    xorq %rax, %rax        # k = 0

.L3_k:
    cmpq %r13, %rax        # k < nj
    jge  .L3_k_end

    # addrE = E + (i*nj + k)*8
    movq %r10, %rcx
    imulq %r13, %rcx
    addq %rax, %rcx
    leaq (%rbp,%rcx,8), %rcx
    movsd (%rcx), %xmm0

    # addrF = F + (k*nl + j)*8
    movq %rax, %rsi
    imulq %r15, %rsi
    addq %r11, %rsi
    leaq (%rdx,%rsi,8), %rsi
    movsd (%rsi), %xmm1

    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2

    incq %rax
    jmp  .L3_k
.L3_k_end:

    # G[i*nl + j] = acc
    movq %r10, %rcx
    imulq %r15, %rcx
    addq %r11, %rcx
    leaq (%r9,%rcx,8), %rcx
    movsd %xmm2, (%rcx)

    incq %r11
    jmp  .L3_j
.L3_j_end:
    incq %r10
    jmp  .L3_i
.L3_i_end:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
