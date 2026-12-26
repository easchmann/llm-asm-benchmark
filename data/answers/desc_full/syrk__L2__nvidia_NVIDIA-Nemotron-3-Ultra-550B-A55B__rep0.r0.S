.section .text
.globl syrk
.type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C = alpha * A * A^T + beta * C  (lower triangle only, row-major)
syrk:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack space for alpha (8 bytes) and beta (8 bytes)
    subq    $16, %rsp
    vmovsd  %xmm0, (%rsp)        # alpha
    vmovsd  %xmm1, 8(%rsp)       # beta

    # Arguments: %rdi=n, %rsi=m, %xmm0=alpha, %xmm1=beta, %rdx=C, %rcx=A
    movq    %rdi, %rbx           # n
    movq    %rsi, %rbp           # m
    movq    %rcx, %r13           # A
    # C remains in %rdx

    xorq    %r14, %r14           # i = 0
.loop_i:
    cmpq    %r14, %rbx
    jge     .end_i

    # row_i_ptr = A + i * m
    movq    %r14, %rax
    imulq   %rbp, %rax
    addq    %r13, %rax
    movq    %rax, %r8            # %r8 = row_i_ptr

    xorq    %r15, %r15           # j_base = 0
.loop_j_group:
    cmpq    %r15, %r14
    jg      .end_j_group

    # Precompute row_j pointers for j0..j3 (zero if invalid)
    # j0 = %r15 (always valid because j_base <= i)
    movq    %r15, %rax
    imulq   %rbp, %rax
    addq    %r13, %rax
    movq    %rax, %r9            # %r9 = row_j0_ptr

    # j1
    leaq    1(%r15), %rax
    cmpq    %rax, %r14
    jg      .skip_j1_ptr
    imulq   %rbp, %rax
    addq    %r13, %rax
    movq    %rax, %r10
    jmp     .has_j1
.skip_j1_ptr:
    xorq    %r10, %r10
.has_j1:

    # j2
    leaq    2(%r15), %rax
    cmpq    %rax, %r14
    jg      .skip_j2_ptr
    imulq   %rbp, %rax
    addq    %r13, %rax
    movq    %rax, %r11
    jmp     .has_j2
.skip_j2_ptr:
    xorq    %r11, %r11
.has_j2:

    # j3
    leaq    3(%r15), %rax
    cmpq    %rax, %r14
    jg      .skip_j3_ptr
    imulq   %rbp, %rax
    addq    %r13, %rax
    movq    %rax, %r12
    jmp     .has_j3
.skip_j3_ptr:
    xorq    %r12, %r12
.has_j3:

    # Initialize 4 accumulators to zero
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    # Vectorized loop over k (4 doubles per iteration)
    xorq    %rax, %rax            # k = 0
    movq    %rbp, %rcx
    shrq    $2, %rcx              # m / 4
    testq   %rcx, %rcx
    jz      .remainder_k_group

.loop_k4_group:
    vmovupd (%r8,%rax,8), %ymm0       # load row_i chunk

    # j0
    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    # j1
    testq   %r10, %r10
    jz      .skip_j1_k
    vmovupd (%r10,%rax,8), %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
.skip_j1_k:

    # j2
    testq   %r11, %r11
    jz      .skip_j2_k
    vmovupd (%r11,%rax,8), %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
.skip_j2_k:

    # j3
    testq   %r12, %r12
    jz      .skip_j3_k
    vmovupd (%r12,%rax,8), %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
.skip_j3_k:

    addq    $4, %rax
    decq    %rcx
    jnz     .loop_k4_group

.remainder_k_group:
    movq    %rbp, %rcx
    andq    $3, %rcx               # m % 4
    testq   %rcx, %rcx
    jz      .store_group

.loop_k1_group:
    vmovsd  (%r8,%rax,8), %xmm0

    # j0
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    # j1
    testq   %r10, %r10
    jz      .skip_j1_k1
    vmovsd  (%r10,%rax,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
.skip_j1_k1:

    # j2
    testq   %r11, %r11
    jz      .skip_j2_k1
    vmovsd  (%r11,%rax,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
.skip_j2_k1:

    # j3
    testq   %r12, %r12
    jz      .skip_j3_k1
    vmovsd  (%r12,%rax,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
.skip_j3_k1:

    incq    %rax
    decq    %rcx
    jnz     .loop_k1_group

.store_group:
    # --- j0 (always valid) ---
    vextractf128 $1, %ymm1, %xmm5
    vaddpd       %xmm5, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1
    vmulsd       (%rsp), %xmm1, %xmm1          # * alpha

    movq    %r14, %rax
    imulq   %rbx, %rax
    addq    %r15, %rax
    vmovsd  (%rdx,%rax,8), %xmm5
    vmulsd  8(%rsp), %xmm5, %xmm5              # * beta
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)

    # --- j1 ---
    testq   %r10, %r10
    jz      .skip_store_j1
    vextractf128 $1, %ymm2, %xmm5
    vaddpd       %xmm5, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2
    vmulsd       (%rsp), %xmm2, %xmm2
    leaq    1(%r15), %rax
    movq    %r14, %r11
    imulq   %rbx, %r11
    addq    %rax, %r11
    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  8(%rsp), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r11,8)
.skip_store_j1:

    # --- j2 ---
    testq   %r11, %r11
    jz      .skip_store_j2
    vextractf128 $1, %ymm3, %xmm5
    vaddpd       %xmm5, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3
    vmulsd       (%rsp), %xmm3, %xmm3
    leaq    2(%r15), %rax
    movq    %r14, %r11
    imulq   %rbx, %r11
    addq    %rax, %r11
    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  8(%rsp), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%r11,8)
.skip_store_j2:

    # --- j3 ---
    testq   %r12, %r12
    jz      .skip_store_j3
    vextractf128 $1, %ymm4, %xmm5
    vaddpd       %xmm5, %xmm4, %xmm4
    vhaddpd      %xmm4, %xmm4, %xmm4
    vmulsd       (%rsp), %xmm4, %xmm4
    leaq    3(%r15), %rax
    movq    %r14, %r11
    imulq   %rbx, %r11
    addq    %rax, %r11
    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  8(%rsp), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)
.skip_store_j3:

    addq    $4, %r15
    jmp     .loop_j_group

.end_j_group:
    incq    %r14
    jmp     .loop_i

.end_i:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
