.text
.globl mm2
.type mm2, @function

mm2:
    # Load stack arguments (B, C, D) before touching rsp via push
    movq 8(%rsp), %r10     # B
    movq 16(%rsp), %r11    # C
    movq 24(%rsp), %rax    # D

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %rcx, %r15        # nl
    movq %r8,  %rbx        # tmp
    movq %r9,  %rbp        # A
    # r10 = B, r11 = C, rax = D
    # xmm0 = alpha, xmm1 = beta (kept untouched)

    # ---------------- Loop 1: tmp = alpha * A * B ----------------
    xorq %rcx, %rcx            # i = 0
.L1_i:
    cmp  %r12, %rcx
    jge  .L1_i_end

    movq %rcx, %rdi
    imulq %r14, %rdi           # i*nk
    leaq (%rbp, %rdi, 8), %r8  # r8 = &A[i*nk]

    movq %rcx, %rsi
    imulq %r13, %rsi           # i*nj
    leaq (%rbx, %rsi, 8), %r9  # r9 = &tmp[i*nj]

    xorq %rdx, %rdx            # j = 0
.L1_j:
    cmp  %r13, %rdx
    jge  .L1_j_end

    xorpd %xmm2, %xmm2         # sum = 0
    xorq %rsi, %rsi            # k = 0
.L1_k:
    cmp  %r14, %rsi
    jge  .L1_k_end

    movsd (%r8, %rsi, 8), %xmm3    # A[i][k]

    movq %rsi, %rdi
    imulq %r13, %rdi
    addq  %rdx, %rdi
    movsd (%r10, %rdi, 8), %xmm4   # B[k][j]

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq %rsi
    jmp  .L1_k
.L1_k_end:

    mulsd %xmm0, %xmm2             # alpha * sum
    movsd %xmm2, (%r9, %rdx, 8)    # tmp[i][j]

    incq %rdx
    jmp  .L1_j
.L1_j_end:

    incq %rcx
    jmp  .L1_i
.L1_i_end:

    # ---------------- Loop 2: D = beta*D + tmp * C ----------------
    xorq %rcx, %rcx            # i = 0
.L2_i:
    cmp  %r12, %rcx
    jge  .L2_i_end

    movq %rcx, %rdi
    imulq %r13, %rdi           # i*nj
    leaq (%rbx, %rdi, 8), %r8  # r8 = &tmp[i*nj]

    movq %rcx, %rsi
    imulq %r15, %rsi           # i*nl
    leaq (%rax, %rsi, 8), %r9  # r9 = &D[i*nl]

    xorq %rdx, %rdx            # j = 0
.L2_j:
    cmp  %r15, %rdx
    jge  .L2_j_end

    xorpd %xmm2, %xmm2         # sum = 0
    xorq %rsi, %rsi            # k = 0
.L2_k:
    cmp  %r13, %rsi
    jge  .L2_k_end

    movsd (%r8, %rsi, 8), %xmm3    # tmp[i][k]

    movq %rsi, %rdi
    imulq %r15, %rdi
    addq  %rdx, %rdi
    movsd (%r11, %rdi, 8), %xmm4   # C[k][j]

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq %rsi
    jmp  .L2_k
.L2_k_end:

    movsd (%r9, %rdx, 8), %xmm5    # D[i][j]
    mulsd %xmm1, %xmm5             # beta * D[i][j]
    addsd %xmm2, %xmm5
    movsd %xmm5, (%r9, %rdx, 8)

    incq %rdx
    jmp  .L2_j
.L2_j_end:

    incq %rcx
    jmp  .L2_i
.L2_i_end:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm2, .-mm2
