.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After pushes, stack offsets for arguments (8 bytes each):
    # A: 56(%rsp), B: 64(%rsp), F: 72(%rsp), C: 80(%rsp), D: 88(%rsp), G: 96(%rsp)
    # Registers on entry (System V):
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    ################################################################
    # Product 1: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    ################################################################
    movq    56(%rsp), %r14        # r14 = A (Y base)
    movq    64(%rsp), %r12        # r12 = B (Z base)
    movq    %r9, %r13             # r13 = E (X base)

    movq    %rsi, %r10            # r10 = nj & -4
    andq    $-4, %r10

    xorq    %rbx, %rbx            # i = 0
L1_i_loop:
    # Zero row i of E (length nj)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    testq   %r10, %r10
    jz      L1_zero_scalar
L1_zero_vec:
    vmovupd %ymm0, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     L1_zero_vec
L1_zero_scalar:
    cmpq    %rsi, %rax
    jge     L1_zero_done
    vmovq   %xmm0, (%r13, %rax, 8)
    addq    $1, %rax
    jmp     L1_zero_scalar
L1_zero_done:

    movq    %r12, %r15            # r15 = Z base (B)

    xorq    %rbp, %rbp            # k = 0
L1_k_loop:
    vbroadcastsd (%r14, %rbp, 8), %ymm0   # broadcast A[i][k]

    xorq    %rax, %rax
    testq   %r10, %r10
    jz      L1_j_scalar
L1_j_vec_loop:
    vmovupd (%r15, %rax, 8), %ymm1        # load B[k][j:j+4]
    vmovupd (%r13, %rax, 8), %ymm2        # load E[i][j:j+4]
    vmulpd  %ymm0, %ymm1, %ymm1           # ymm1 = A[i][k] * B[k][j:j+4]
    vaddpd  %ymm1, %ymm2, %ymm2           # ymm2 += ymm1
    vmovupd %ymm2, (%r13, %rax, 8)        # store E[i][j:j+4]
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     L1_j_vec_loop

L1_j_scalar:
    cmpq    %rsi, %rax
    jge     L1_j_done
L1_j_scalar_loop:
    vmovsd  (%r15, %rax, 8), %xmm1        # load B[k][j]
    vmovsd  (%r13, %rax, 8), %xmm2        # load E[i][j]
    vmulsd  %xmm0, %xmm1, %xmm1           # xmm1 = A[i][k] * B[k][j]
    vaddsd  %xmm1, %xmm2, %xmm2           # xmm2 += xmm1
    vmovsd  %xmm2, (%r13, %rax, 8)        # store E[i][j]
    addq    $1, %rax
    cmpq    %rsi, %rax
    jne     L1_j_scalar_loop
L1_j_done:

    leaq    (%r15, %rsi, 8), %r15         # r15 += 8*nj (next row of B)

    addq    $1, %rbp
    cmpq    %rdx, %rbp
    jne     L1_k_loop

    leaq    (%r13, %rsi, 8), %r13         # r13 += 8*nj (next row of E)
    leaq    (%r14, %rdx, 8), %r14         # r14 += 8*nk (next row of A)

    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jne     L1_i_loop

    ################################################################
    # Product 2: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    ################################################################
    movq    80(%rsp), %r14        # r14 = C (Y base)
    movq    88(%rsp), %r12        # r12 = D (Z base)
    movq    72(%rsp), %r13        # r13 = F (X base)

    movq    %rcx, %r10            # r10 = nl & -4
    andq    $-4, %r10

    xorq    %rbx, %rbx            # i = 0
L2_i_loop:
    # Zero row i of F (length nl)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    testq   %r10, %r10
    jz      L2_zero_scalar
L2_zero_vec:
    vmovupd %ymm0, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     L2_zero_vec
L2_zero_scalar:
    cmpq    %rcx, %rax
    jge     L2_zero_done
    vmovq   %xmm0, (%r13, %rax, 8)
    addq    $1, %rax
    jmp     L2_zero_scalar
L2_zero_done:

    movq    %r12, %r15            # r15 = Z base (D)

    xorq    %rbp, %rbp            # k = 0
L2_k_loop:
    vbroadcastsd (%r14, %rbp, 8), %ymm0   # broadcast C[i][k]

    xorq    %rax, %rax
    testq   %r10, %r10
    jz      L2_j_scalar
L2_j_vec_loop:
    vmovupd (%r15, %rax, 8), %ymm1        # load D[k][j:j+4]
    vmovupd (%r13, %rax, 8), %ymm2        # load F[i][j:j+4]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     L2_j_vec_loop

L2_j_scalar:
    cmpq    %rcx, %rax
    jge     L2_j_done
L2_j_scalar_loop:
    vmovsd  (%r15, %rax, 8), %xmm1
    vmovsd  (%r13, %rax, 8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13, %rax, 8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jne     L2_j_scalar_loop
L2_j_done:

    leaq    (%r15, %rcx, 8), %r15         # r15 += 8*nl (next row of D)

    addq    $1, %rbp
    cmpq    %r8, %rbp
    jne     L2_k_loop

    leaq    (%r13, %rcx, 8), %r13         # r13 += 8*nl (next row of F)
    leaq    (%r14, %r8, 8), %r14          # r14 += 8*nm (next row of C)

    addq    $1, %rbx
    cmpq    %rsi, %rbx
    jne     L2_i_loop

    ################################################################
    # Product 3: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    ################################################################
    movq    %r9, %r14             # r14 = E (Y base)
    movq    72(%rsp), %r12        # r12 = F (Z base)
    movq    96(%rsp), %r13        # r13 = G (X base)

    movq    %rcx, %r10            # r10 = nl & -4
    andq    $-4, %r10

    xorq    %rbx, %rbx            # i = 0
L3_i_loop:
    # Zero row i of G (length nl)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    testq   %r10, %r10
    jz      L3_zero_scalar
L3_zero_vec:
    vmovupd %ymm0, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     L3_zero_vec
L3_zero_scalar:
    cmpq    %rcx, %rax
    jge     L3_zero_done
    vmovq   %xmm0, (%r13, %rax, 8)
    addq    $1, %rax
    jmp     L3_zero_scalar
L3_zero_done:

    movq    %r12, %r15            # r15 = Z base (F)

    xorq    %rbp, %rbp            # k = 0
L3_k_loop:
    vbroadcastsd (%r14, %rbp, 8), %ymm0   # broadcast E[i][k]

    xorq    %rax, %rax
    testq   %r10, %r10
    jz      L3_j_scalar
L3_j_vec_loop:
    vmovupd (%r15, %rax, 8), %ymm1        # load F[k][j:j+4]
    vmovupd (%r13, %rax, 8), %ymm2        # load G[i][j:j+4]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     L3_j_vec_loop

L3_j_scalar:
    cmpq    %rcx, %rax
    jge     L3_j_done
L3_j_scalar_loop:
    vmovsd  (%r15, %rax, 8), %xmm1
    vmovsd  (%r13, %rax, 8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13, %rax, 8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jne     L3_j_scalar_loop
L3_j_done:

    leaq    (%r15, %rcx, 8), %r15         # r15 += 8*nl (next row of F)

    addq    $1, %rbp
    cmpq    %rsi, %rbp
    jne     L3_k_loop

    leaq    (%r13, %rcx, 8), %r13         # r13 += 8*nl (next row of G)
    leaq    (%r14, %rsi, 8), %r14         # r14 += 8*nj (next row of E)

    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jne     L3_i_loop

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
