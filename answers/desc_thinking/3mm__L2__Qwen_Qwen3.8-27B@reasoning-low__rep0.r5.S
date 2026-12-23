    .code64
    .globl mm3
    .text
    .p2align 4

mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $88, %rsp

    # Save callee-saved registers
    movq %rbx, -8(%rbp)
    movq %r12, -16(%rbp)
    movq %r13, -24(%rbp)
    movq %r14, -32(%rbp)
    movq %r15, -40(%rbp)

    # Save dimension arguments (below saved registers)
    movq %rdi, -48(%rbp)    # ni
    movq %rsi, -56(%rbp)    # nj
    movq %rdx, -64(%rbp)    # nk
    movq %rcx, -72(%rbp)    # nl
    movq %r8,  -80(%rbp)    # nm

    # Load matrix pointers from stack
    movq 16(%rbp), %rbx     # A
    movq 24(%rbp), %r12     # B
    movq 32(%rbp), %r13     # F
    movq 40(%rbp), %r14     # C
    movq 48(%rbp), %r15     # D
    # G is at 56(%rbp)

    # ============================================================
    # Step 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    # E(i,j) = sum_k A(i,k) * B(k,j)
    # ============================================================
    movq -48(%rbp), %rdi    # ni (rows)
    movq -56(%rbp), %rsi    # nj (cols)
    movq -64(%rbp), %rdx    # nk (inner)

    xorq %r10, %r10         # i = 0
.L1_i:
    cmpq %rdi, %r10
    jae .L1_end_i

    # r8 = &A[i*nk]
    movq %r10, %rax
    imulq %rdx, %rax
    leaq (%rbx, %rax, 8), %r8

    xorq %r11, %r11         # j = 0
.L1_j:
    cmpq %rsi, %r11
    jae .L1_end_j

    # Vectorized path: 4 doubles per YMM
    movq %rsi, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl  .L1_j_tail

    vpxorq %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx         # k = 0
.L1_kv:
    cmpq %rdx, %rcx
    jae .L1_end_kv

    # Load B(k, j..j+3)
    movq %rcx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd (%r12, %rax, 8), %ymm1

    # Load A(i, k), broadcast
    vmovsd (%r8, %rcx, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rcx
    jmp .L1_kv
.L1_end_kv:

    # Store E(i, j..j+3)
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd %ymm0, (%r9, %rax, 8)

    addq $4, %r11
    jmp .L1_j

.L1_j_tail:
    cmpq %rsi, %r11
    jae .L1_end_j

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rcx, %rcx
.L1_ks:
    cmpq %rdx, %rcx
    jae .L1_end_ks

    movsd (%r8, %rcx, 8), %xmm1
    movq %rcx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    mulsd (%r12, %rax, 8), %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .L1_ks
.L1_end_ks:

    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd %xmm0, (%r9, %rax, 8)

    incq %r11
    jmp .L1_j_tail

.L1_end_j:
    incq %r10
    jmp .L1_i
.L1_end_i:

    # ============================================================
    # Step 2: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    # F(i,j) = sum_m C(i,m) * D(m,j)
    # ============================================================
    movq -56(%rbp), %rdi    # nj (rows)
    movq -72(%rbp), %rsi    # nl (cols)
    movq -80(%rbp), %rdx    # nm (inner)

    xorq %r10, %r10
.L2_i:
    cmpq %rdi, %r10
    jae .L2_end_i

    # r8 = &C[i*nm]
    movq %r10, %rax
    imulq %rdx, %rax
    leaq (%r14, %rax, 8), %r8

    xorq %r11, %r11
.L2_j:
    cmpq %rsi, %r11
    jae .L2_end_j

    movq %rsi, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl  .L2_j_tail

    vpxorq %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx
.L2_kv:
    cmpq %rdx, %rcx
    jae .L2_end_kv

    # Load D(m, j..j+3)
    movq %rcx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd (%r15, %rax, 8), %ymm1

    # Load C(i, m), broadcast
    vmovsd (%r8, %rcx, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rcx
    jmp .L2_kv
.L2_end_kv:

    # Store F(i, j..j+3)
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd %ymm0, (%r13, %rax, 8)

    addq $4, %r11
    jmp .L2_j

.L2_j_tail:
    cmpq %rsi, %r11
    jae .L2_end_j

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rcx, %rcx
.L2_ks:
    cmpq %rdx, %rcx
    jae .L2_end_ks

    movsd (%r8, %rcx, 8), %xmm1
    movq %rcx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    mulsd (%r15, %rax, 8), %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .L2_ks
.L2_end_ks:

    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd %xmm0, (%r13, %rax, 8)

    incq %r11
    jmp .L2_j_tail

.L2_end_j:
    incq %r10
    jmp .L2_i
.L2_end_i:

    # ============================================================
    # Step 3: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    # G(i,j) = sum_j2 E(i,j2) * F(j2,j)
    # ============================================================
    movq -48(%rbp), %rdi    # ni (rows)
    movq -72(%rbp), %rsi    # nl (cols)
    movq -56(%rbp), %rdx    # nj (inner)

    xorq %r10, %r10
.L3_i:
    cmpq %rdi, %r10
    jae .L3_end_i

    # r8 = &E[i*nj]
    movq %r10, %rax
    imulq %rdx, %rax
    leaq (%r9, %rax, 8), %r8

    xorq %r11, %r11
.L3_j:
    cmpq %rsi, %r11
    jae .L3_end_j

    movq %rsi, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl  .L3_j_tail

    vpxorq %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx
.L3_kv:
    cmpq %rdx, %rcx
    jae .L3_end_kv

    # Load F(j2, j..j+3)
    movq %rcx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd (%r13, %rax, 8), %ymm1

    # Load E(i, j2), broadcast
    vmovsd (%r8, %rcx, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rcx
    jmp .L3_kv
.L3_end_kv:

    # Store G(i, j..j+3)
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd %ymm0, 56(%rbp, %rax, 8)

    addq $4, %r11
    jmp .L3_j

.L3_j_tail:
    cmpq %rsi, %r11
    jae .L3_end_j

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rcx, %rcx
.L3_ks:
    cmpq %rdx, %rcx
    jae .L3_end_ks

    movsd (%r8, %rcx, 8), %xmm1
    movq %rcx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    mulsd (%r13, %rax, 8), %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .L3_ks
.L3_end_ks:

    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd %xmm0, 56(%rbp, %rax, 8)

    incq %r11
    jmp .L3_j_tail

.L3_end_j:
    incq %r10
    jmp .L3_i
.L3_end_i:

    # ============================================================
    # Epilogue
    # ============================================================
    vzeroupper

    # Restore callee-saved registers
    movq -8(%rbp), %rbx
    movq -16(%rbp), %r12
    movq -24(%rbp), %r13
    movq -32(%rbp), %r14
    movq -40(%rbp), %r15

    leave
    ret

    .section .note.GNU-stack,"",@progbits
