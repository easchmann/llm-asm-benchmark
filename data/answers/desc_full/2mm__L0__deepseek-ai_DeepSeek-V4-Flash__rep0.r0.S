    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r8      # ni
    movq    %rsi, %r9      # nj
    movq    %rdx, %r10     # nk
    movq    %rcx, %r11     # nl
    movsd   %xmm0,  -8(%rbp)   # alpha
    movsd   %xmm1, -16(%rbp)   # beta
    movq    16(%rbp), %r12     # tmp
    movq    24(%rbp), %r13     # A
    movq    32(%rbp), %r14     # B
    movq    40(%rbp), %r15     # C
    movq    48(%rbp), %rbx     # D

    # Compute ni * nj for tmp indexing
    movq    %r8, %rax
    imulq   %r9, %rax
    movq    %rax, -24(%rbp)    # ni*nj

    # Step 1: tmp = alpha * A * B
    xorq    %rsi, %rsi         # i = 0
.L1_loop_i:
    cmpq    %r8, %rsi
    jge     .L1_done_i
    xorq    %rdi, %rdi         # j = 0
.L1_loop_j:
    cmpq    %r9, %rdi
    jge     .L1_done_j

    # tmp[i*nj + j] = 0
    movq    %rsi, %rax
    imulq   %r9, %rax
    addq    %rdi, %rax
    leaq    (%r12,%rax,8), %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    # Inner k loop (vectorized by 4)
    xorq    %rdx, %rdx         # k = 0
.L1_loop_k:
    cmpq    %r10, %rdx
    jge     .L1_done_k

    # Load alpha broadcast
    vbroadcastsd -8(%rbp), %ymm1

    # Compute A index: i*nk + k
    movq    %rsi, %rax
    imulq   %r10, %rax
    addq    %rdx, %rax
    vmovupd (%r13,%rax,8), %ymm2   # A[i][k:k+4]

    # Compute B index: k*nj + j
    movq    %rdx, %rax
    imulq   %r9, %rax
    addq    %rdi, %rax
    vmovupd (%r14,%rax,8), %ymm3   # B[k][j:j+4]

    vmulpd  %ymm2, %ymm3, %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4

    vaddpd  (%rcx), %ymm4, %ymm5
    vmovupd %ymm5, (%rcx)

    addq    $4, %rdx
    jmp     .L1_loop_k

.L1_done_k:
    incq    %rdi
    jmp     .L1_loop_j
.L1_done_j:
    incq    %rsi
    jmp     .L1_loop_i
.L1_done_i:

    # Step 2: D = beta * D + tmp * C
    xorq    %rsi, %rsi         # i = 0
.L2_loop_i:
    cmpq    %r8, %rsi
    jge     .L2_done_i
    xorq    %rdi, %rdi         # j = 0
.L2_loop_j:
    cmpq    %r11, %rdi
    jge     .L2_done_j

    # Index D: i*nl + j
    movq    %rsi, %rax
    imulq   %r11, %rax
    addq    %rdi, %rax
    leaq    (%rbx,%rax,8), %r15   # D_ptr

    # D[i][j] *= beta
    vbroadcastsd -16(%rbp), %ymm1
    vmovupd (%r15), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r15)

    # Inner k loop (vectorized by 4)
    xorq    %rdx, %rdx         # k = 0
.L2_loop_k:
    cmpq    %r9, %rdx
    jge     .L2_done_k

    # tmp[i*nj + k]
    movq    %rsi, %rax
    imulq   %r9, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax,8), %rcx
    vmovupd (%rcx), %ymm2

    # C[k*nl + j]
    movq    %rdx, %rax
    imulq   %r11, %rax
    addq    %rdi, %rax
    leaq    (%r14,%rax,8), %rcx   # NOTE: Use r14 (B?) but we reuse for C? Actually C is at 40(%rbp), which we saved in r15, so we need to re-fetch.
    # C is argument 5, stored at 40(%rbp) — we have it in r15, but we clobbered r15. So we must reload.
    movq    40(%rbp), %r10        # reload C (temp use r10)
    leaq    (%r10,%rax,8), %rcx
    vmovupd (%rcx), %ymm3

    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  (%r15), %ymm4, %ymm0
    vmovupd %ymm0, (%r15)

    addq    $4, %rdx
    jmp     .L2_loop_k

.L2_done_k:
    incq    %rdi
    jmp     .L2_loop_j
.L2_done_j:
    incq    %rsi
    jmp     .L2_loop_i
.L2_done_i:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
