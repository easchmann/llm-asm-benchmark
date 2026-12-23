.text
.globl mm2
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load integer sizes
    movq %rdi, %r12   # ni
    movq %rsi, %r13   # nj
    movq %rdx, %r14   # nk
    movq %rcx, %r15   # nl

    # Save floating-point scalars in non‑conflicting registers
    movapd %xmm0, %xmm8   # alpha
    movapd %xmm1, %xmm9   # beta

    # Load pointer arguments
    movq %r8, %rbx    # tmp
    movq %r9, %rdi    # A
    movq 16(%rbp), %rsi   # B
    movq 24(%rbp), %rdx   # C
    movq 32(%rbp), %rcx   # D

    # ------------------------------------------------------------
    # First loop:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # for i in 0..ni-1
    xorq %r8, %r8
.L1_i:
    cmpq %r12, %r8
    jge .L1_end

    # for j in 0..nj-1
    xorq %r9, %r9
.L1_j:
    cmpq %r13, %r9
    jge .L1_j_end

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # for k in 0..nk-1
    xorq %r10, %r10
.L1_k:
    cmpq %r14, %r10
    jge .L1_k_end

    # A[i*nk + k] * B[k*nj + j]
    movq %r8, %rax
    imulq %r14, %rax
    addq %r10, %rax
    movsd (%rdi,%rax,8), %xmm1   # a_val

    movq %r10, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd (%rsi,%rax,8), %xmm2   # b_val

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %r10
    jmp .L1_k

.L1_k_end:
    # tmp[i*nj + j] = sum * alpha
    mulsd %xmm8, %xmm0

    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm0, (%rbx,%rax,8)

    incq %r9
    jmp .L1_j

.L1_j_end:
    incq %r8
    jmp .L1_i

.L1_end:

    # ------------------------------------------------------------
    # Second loop:  D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
    # for i in 0..ni-1
    xorq %r8, %r8
.L2_i:
    cmpq %r12, %r8
    jge .L2_end

    # for j in 0..nl-1
    xorq %r9, %r9
.L2_j:
    cmpq %r15, %r9
    jge .L2_j_end

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # for k in 0..nj-1
    xorq %r10, %r10
.L2_k:
    cmpq %r13, %r10
    jge .L2_k_end

    # tmp[i*nj + k] * C[k*nl + j]
    movq %r8, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%rbx,%rax,8), %xmm1   # t_val

    movq %r10, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movsd (%rdx,%rax,8), %xmm2   # c_val

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %r10
    jmp .L2_k

.L2_k_end:
    # D[i*nl + j] = beta * D[i*nl + j] + sum
    movq %r8, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movsd (%rcx,%rax,8), %xmm1   # d_val
    mulsd %xmm9, %xmm1           # beta * d_val
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rcx,%rax,8)

    incq %r9
    jmp .L2_j

.L2_j_end:
    incq %r8
    jmp .L2_i

.L2_end:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
