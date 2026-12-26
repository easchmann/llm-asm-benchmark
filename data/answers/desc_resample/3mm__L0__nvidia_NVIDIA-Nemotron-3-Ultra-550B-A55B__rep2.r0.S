.section .text
.globl mm3
.type mm3, @function
.align 16
mm3:
    # Prologue: set up frame pointer and save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save register arguments (first 6) to stack for later phases
    subq    $48, %rsp
    movq    %rdi, 0(%rsp)      # ni
    movq    %rsi, 8(%rsp)      # nj
    movq    %rdx, 16(%rsp)     # nk
    movq    %rcx, 24(%rsp)     # nl
    movq    %r8,  32(%rsp)     # nm
    movq    %r9,  40(%rsp)     # E

    # Stack arguments (7th onwards) are at fixed offsets from %rbp:
    # 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F, 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G

    ###########################################################################
    # Phase 1: E = A * B   (A: ni x nk, B: nk x nj, E: ni x nj)
    ###########################################################################
    movq    0(%rsp),   %r11    # ni
    movq    8(%rsp),   %r10    # nj
    movq    16(%rsp),  %r9     # nk
    movq    40(%rsp),  %r8     # E
    movq    16(%rbp),  %rdi    # A
    movq    24(%rbp),  %rsi    # B

    xorq    %r12, %r12         # i = 0
.Lp1_i_loop:
    # Zero row i of E
    movq    %r12, %rax
    imulq   %r10, %rax         # i * nj
    salq    $3, %rax           # *8
    addq    %r8, %rax          # %rax = &E[i*nj]

    movq    %r10, %r14
    shrq    $2, %r14           # nj/4
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r14, %r14
    jz      .Lp1_zero_scalar
.Lp1_zero_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %r14
    jnz     .Lp1_zero_vec
.Lp1_zero_scalar:
    movq    %r10, %r14
    andq    $3, %r14           # nj % 4
    testq   %r14, %r14
    jz      .Lp1_zero_done
.Lp1_zero_scalar_loop:
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %r14
    jnz     .Lp1_zero_scalar_loop
.Lp1_zero_done:

    # Middle loop over k
    xorq    %r13, %r13         # k = 0
.Lp1_k_loop:
    # Load A[i*nk + k] (broadcast to ymm1)
    movq    %r12, %rax
    imulq   %r9, %rax          # i * nk
    addq    %r13, %rax         # + k
    salq    $3, %rax
    vmovsd  (%rdi,%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B_row = B + k*nj*8
    movq    %r13, %rax
    imulq   %r10, %rax
    salq    $3, %rax
    addq    %rsi, %rax         # %rax = &B[k*nj]

    # E_row = E + i*nj*8
    movq    %r12, %r14
    imulq   %r10, %r14
    salq    $3, %r14
    addq    %r8, %r14          # %r14 = &E[i*nj]

    # Vectorized inner loop over j (step 4)
    movq    %r10, %r15
    shrq    $2, %r15           # nj/4
    testq   %r15, %r15
    jz      .Lp1_inner_scalar
.Lp1_inner_vec:
    vmovupd (%rax), %ymm2              # load B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2        # a * B
    vaddpd  (%r14), %ymm2, %ymm2       # + E
    vmovupd %ymm2, (%r14)              # store E
    addq    $32, %rax
    addq    $32, %r14
    decq    %r15
    jnz     .Lp1_inner_vec
.Lp1_inner_scalar:
    movq    %r10, %r15
    andq    $3, %r15           # nj % 4
    testq   %r15, %r15
    jz      .Lp1_k_inc
.Lp1_inner_scalar_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14)
    addq    $8, %rax
    addq    $8, %r14
    decq    %r15
    jnz     .Lp1_inner_scalar_loop

.Lp1_k_inc:
    incq    %r13
    cmpq    %r9, %r13
    jl      .Lp1_k_loop

    incq    %r12
    cmpq    %r11, %r12
    jl      .Lp1_i_loop

    ###########################################################################
    # Phase 2: F = C * D   (C: nj x nm, D: nm x nl, F: nj x nl)
    ###########################################################################
    movq    8(%rsp),   %r11    # nj
    movq    32(%rsp),  %r10    # nm
    movq    24(%rsp),  %r9     # nl
    movq    32(%rbp),  %r8     # F
    movq    40(%rbp),  %rdi    # C
    movq    48(%rbp),  %rsi    # D

    xorq    %r12, %r12         # i = 0
.Lp2_i_loop:
    # Zero row i of F
    movq    %r12, %rax
    imulq   %r9, %rax          # i * nl
    salq    $3, %rax
    addq    %r8, %rax          # %rax = &F[i*nl]

    movq    %r9, %r14
    shrq    $2, %r14           # nl/4
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r14, %r14
    jz      .Lp2_zero_scalar
.Lp2_zero_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %r14
    jnz     .Lp2_zero_vec
.Lp2_zero_scalar:
    movq    %r9, %r14
    andq    $3, %r14           # nl % 4
    testq   %r14, %r14
    jz      .Lp2_zero_done
.Lp2_zero_scalar_loop:
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %r14
    jnz     .Lp2_zero_scalar_loop
.Lp2_zero_done:

    # Middle loop over k (0..nm-1)
    xorq    %r13, %r13         # k = 0
.Lp2_k_loop:
    # Load C[i*nm + k]
    movq    %r12, %rax
    imulq   %r10, %rax         # i * nm
    addq    %r13, %rax         # + k
    salq    $3, %rax
    vmovsd  (%rdi,%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # D_row = D + k*nl*8
    movq    %r13, %rax
    imulq   %r9, %rax
    salq    $3, %rax
    addq    %rsi, %rax         # %rax = &D[k*nl]

    # F_row = F + i*nl*8
    movq    %r12, %r14
    imulq   %r9, %r14
    salq    $3, %r14
    addq    %r8, %r14          # %r14 = &F[i*nl]

    # Vectorized inner loop over j (step 4)
    movq    %r9, %r15
    shrq    $2, %r15           # nl/4
    testq   %r15, %r15
    jz      .Lp2_inner_scalar
.Lp2_inner_vec:
    vmovupd (%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r14), %ymm2, %ymm2
    vmovupd %ymm2, (%r14)
    addq    $32, %rax
    addq    $32, %r14
    decq    %r15
    jnz     .Lp2_inner_vec
.Lp2_inner_scalar:
    movq    %r9, %r15
    andq    $3, %r15           # nl % 4
    testq   %r15, %r15
    jz      .Lp2_k_inc
.Lp2_inner_scalar_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14)
    addq    $8, %rax
    addq    $8, %r14
    decq    %r15
    jnz     .Lp2_inner_scalar_loop

.Lp2_k_inc:
    incq    %r13
    cmpq    %r10, %r13
    jl      .Lp2_k_loop

    incq    %r12
    cmpq    %r11, %r12
    jl      .Lp2_i_loop

    ###########################################################################
    # Phase 3: G = E * F   (E: ni x nj, F: nj x nl, G: ni x nl)
    ###########################################################################
    movq    0(%rsp),   %r11    # ni
    movq    8(%rsp),   %r10    # nj
    movq    24(%rsp),  %r9     # nl
    movq    56(%rbp),  %r8     # G
    movq    40(%rsp),  %rdi    # E (saved pointer)
    movq    32(%rbp),  %rsi    # F

    xorq    %r12, %r12         # i = 0
.Lp3_i_loop:
    # Zero row i of G
    movq    %r12, %rax
    imulq   %r9, %rax          # i * nl
    salq    $3, %rax
    addq    %r8, %rax          # %rax = &G[i*nl]

    movq    %r9, %r14
    shrq    $2, %r14           # nl/4
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r14, %r14
    jz      .Lp3_zero_scalar
.Lp3_zero_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %r14
    jnz     .Lp3_zero_vec
.Lp3_zero_scalar:
    movq    %r9, %r14
    andq    $3, %r14           # nl % 4
    testq   %r14, %r14
    jz      .Lp3_zero_done
.Lp3_zero_scalar_loop:
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %r14
    jnz     .Lp3_zero_scalar_loop
.Lp3_zero_done:

    # Middle loop over k (0..nj-1)
    xorq    %r13, %r13         # k = 0
.Lp3_k_loop:
    # Load E[i*nj + k]
    movq    %r12, %rax
    imulq   %r10, %rax         # i * nj
    addq    %r13, %rax         # + k
    salq    $3, %rax
    vmovsd  (%rdi,%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # F_row = F + k*nl*8
    movq    %r13, %rax
    imulq   %r9, %rax
    salq    $3, %rax
    addq    %rsi, %rax         # %rax = &F[k*nl]

    # G_row = G + i*nl*8
    movq    %r12, %r14
    imulq   %r9, %r14
    salq    $3, %r14
    addq    %r8, %r14          # %r14 = &G[i*nl]

    # Vectorized inner loop over j (step 4)
    movq    %r9, %r15
    shrq    $2, %r15           # nl/4
    testq   %r15, %r15
    jz      .Lp3_inner_scalar
.Lp3_inner_vec:
    vmovupd (%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r14), %ymm2, %ymm2
    vmovupd %ymm2, (%r14)
    addq    $32, %rax
    addq    $32, %r14
    decq    %r15
    jnz     .Lp3_inner_vec
.Lp3_inner_scalar:
    movq    %r9, %r15
    andq    $3, %r15           # nl % 4
    testq   %r15, %r15
    jz      .Lp3_k_inc
.Lp3_inner_scalar_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14)
    addq    $8, %rax
    addq    $8, %r14
    decq    %r15
    jnz     .Lp3_inner_scalar_loop

.Lp3_k_inc:
    incq    %r13
    cmpq    %r10, %r13
    jl      .Lp3_k_loop

    incq    %r12
    cmpq    %r11, %r12
    jl      .Lp3_i_loop

    ###########################################################################
    # Epilogue
    ###########################################################################
    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

.size mm3, .-mm3
