    .code64
    .globl mm3
    .text
    .p2align 4

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    # Save scalar arguments
    movq %rdi, -8(%rbp)    # ni
    movq %rsi, -16(%rbp)   # nj
    movq %rdx, -24(%rbp)   # nk
    movq %rcx, -32(%rbp)   # nl
    movq %r8,  -40(%rbp)   # nm
    # %r9 = E

    movq 16(%rbp), %rbx    # A
    movq 24(%rbp), %r12    # B
    movq 32(%rbp), %r13    # F
    movq 40(%rbp), %r14    # C
    movq 48(%rbp), %r15    # D
    # G at 56(%rbp)

    # ============================================================
    # Step 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    # E(i,j) = sum_k A(i,k) * B(k,j)
    # ============================================================
    movq -8(%rbp),  %rdi   # ni
    movq -16(%rbp), %rsi   # nj
    movq -24(%rbp), %rdx   # nk

    xorq %r10, %r10        # i = 0
.L1_i:
    cmpq %rdi, %r10
    jae .L1_end_i

    movq %r10, %rax
    imulq %rdx, %rax
    leaq (%rbx, %rax, 8), %r8   # &A[i*nk]

    xorq %r11, %r11        # j = 0
.L1_j:
    cmpq %rsi, %r11
    jae .L1_end_j

    movq %rsi, %rax
    subq %r11, %rax
    cmpq $8, %rax
    jl  .L1_j_tail

    vpxorq %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx        # k = 0
.L1_kv:
    cmpq %rdx, %rcx
    jae .L1_end_kv

    movq %rcx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd (%r12, %rax, 8), %ymm1

    vmovsd (%r8, %rcx, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rcx
    jmp .L1_kv
.L1_end_kv:

    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd %ymm0, (%r9, %rax, 8)

    addq $8, %r11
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
    movq -16(%rbp), %rdi   # nj
    movq -32(%rbp), %rsi   # nl
    movq -40(%rbp), %rdx   # nm

    xorq %r10, %r10
.L2_i:
    cmpq %rdi, %r10
    jae .L2_end_i

    movq %r10, %rax
    imulq %rdx, %rax
    leaq (%r14, %rax, 8), %r8   # &C[i*nm]

    xorq %r11, %r11
.L2_j:
    cmpq %rsi, %r11
    jae .L2_end_j

    movq %rsi, %rax
    subq %r11, %rax
    cmpq $8, %rax
    jl  .L2_j_tail

    vpxorq %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx
.L2_kv:
    cmpq %rdx, %rcx
    jae .L2_end_kv

    movq %rcx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd (%r15, %rax, 8), %ymm1

    vmovsd (%r8, %rcx, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rcx
    jmp .L2_kv
.L2_end_kv:

    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd %ymm0, (%r13, %rax, 8)

    addq $8, %r11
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
    movq -8(%rbp),  %rdi   # ni
    movq -32(%rbp), %rsi   # nl
    movq -16(%rbp), %rdx   # nj

    xorq %r10, %r10
.L3_i:
    cmpq %rdi, %r10
    jae .L3_end_i

    movq %r10, %rax
    imulq %rdx, %rax
    leaq (%r9, %rax, 8), %r8   # &E[i*nj]

    xorq %r11, %r11
.L3_j:
    cmpq %rsi, %r11
    jae .L3_end_j

    movq %rsi, %rax
    subq %r11, %rax
    cmpq $8, %rax
    jl  .L3_j_tail

    vpxorq %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx
.L3_kv:
    cmpq %rdx, %rcx
    jae .L3_end_kv

    movq %rcx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd (%r13, %rax, 8), %ymm1

    vmovsd (%r8, %rcx, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rcx
    jmp .L3_kv
.L3_end_kv:

    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    vmovupd %ymm0, 56(%rbp, %rax, 8)

    addq $8, %r11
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
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .note.GNU-stack,"",@progbits
