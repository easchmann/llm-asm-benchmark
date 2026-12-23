.text
.globl mm2
.type mm2,@function
mm2:
    # Load stack-passed pointer arguments (B, C, D) before touching rsp.
    movq 8(%rsp), %r10    # B
    movq 16(%rsp), %r11   # C
    movq 24(%rsp), %rax   # D

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    movq %r8,  %rbx    # tmp
    movq %r9,  %rbp    # A
    movq %rax, %r9     # D

    movapd %xmm0, %xmm14   # alpha
    movapd %xmm1, %xmm15   # beta

    # ---------------- loop1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----------------
    xorq %r8, %r8            # i = 0
.L1_i:
    cmpq %r12, %r8
    jge .L1_i_end

    movq %r8, %rsi
    imulq %r14, %rsi          # rsi = i*nk  (row offset into A)

    xorq %rcx, %rcx           # j = 0
.L1_j:
    cmpq %r13, %rcx
    jge .L1_j_end

    xorpd %xmm0, %xmm0        # accumulator = 0

    xorq %rdx, %rdx           # k = 0
.L1_k:
    cmpq %r14, %rdx
    jge .L1_k_end

    leaq (%rsi,%rdx), %rax
    movsd (%rbp,%rax,8), %xmm1    # A[i][k]

    movq %rdx, %rdi
    imulq %r13, %rdi          # k*nj
    addq %rcx, %rdi            # + j
    movsd (%r10,%rdi,8), %xmm2   # B[k][j]

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .L1_k
.L1_k_end:

    mulsd %xmm14, %xmm0       # *= alpha

    movq %r8, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd %xmm0, (%rbx,%rax,8)    # store tmp[i][j]

    incq %rcx
    jmp .L1_j
.L1_j_end:

    incq %r8
    jmp .L1_i
.L1_i_end:

    # ---------------- loop2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ----------------
    xorq %r8, %r8             # i = 0
.L2_i:
    cmpq %r12, %r8
    jge .L2_i_end

    movq %r8, %rbp
    imulq %r13, %rbp           # iTmp = i*nj   (rbp: A no longer needed)
    movq %r8, %r10
    imulq %r15, %r10           # iD = i*nl    (r10: B no longer needed)

    xorq %rcx, %rcx            # j = 0
.L2_j:
    cmpq %r15, %rcx
    jge .L2_j_end

    xorpd %xmm0, %xmm0

    xorq %rdx, %rdx            # k = 0
.L2_k:
    cmpq %r13, %rdx
    jge .L2_k_end

    leaq (%rbp,%rdx), %rax
    movsd (%rbx,%rax,8), %xmm1    # tmp[i][k]

    movq %rdx, %rsi
    imulq %r15, %rsi            # k*nl
    addq %rcx, %rsi
    movsd (%r11,%rsi,8), %xmm2    # C[k][j]

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .L2_k
.L2_k_end:

    leaq (%r10,%rcx), %rdi
    movsd (%r9,%rdi,8), %xmm3      # D[i][j]
    mulsd %xmm15, %xmm3            # beta * D[i][j]
    addsd %xmm0, %xmm3             # + sum
    movsd %xmm3, (%r9,%rdi,8)      # store D[i][j]

    incq %rcx
    jmp .L2_j
.L2_j_end:

    incq %r8
    jmp .L2_i
.L2_i_end:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size mm2, .-mm2
