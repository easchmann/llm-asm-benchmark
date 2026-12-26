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

    # Registers on entry (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack arguments (after pushes, rsp+56 .. rsp+96):
    # 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G

    # ------------------------------------------------------------------
    # Product 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    # p = ni (rdi), r = nk (rdx), q = nj (rsi)
    # X = E (r9), Y = A (56(%rsp)), Z = B (64(%rsp))
    # ------------------------------------------------------------------
    movq    56(%rsp), %r14        # Y_base = A
    movq    64(%rsp), %r12        # Z_base = B
    movq    %r9, %r13             # X_base = E
    movq    %rsi, %r10            # q = nj
    andq    $-4, %r10             # r10 = q & -4 (vector loop bound)

    xorq    %rbx, %rbx            # i = 0
.L_i_loop1:
    # Zero row i of X (E)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L_zero_vec1:
    vmovupd %ymm0, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .L_zero_vec1
.L_zero_sca1:
    cmpq    %rsi, %rax
    jge     .L_zero_done1
    vmovsd  %xmm0, (%r13, %rax, 8)
    incq    %rax
    jmp     .L_zero_sca1
.L_zero_done1:

    # Inner loop over k
    xorq    %rbp, %rbp            # k = 0
    movq    %r12, %r15            # r15 = current row of Z (starts at Z_base)
.L_k_loop1:
    # Broadcast Y[i][k] into ymm0 (via xmm3)
    vmovsd  (%r14, %rbp, 8), %xmm3
    vbroadcastsd %xmm3, %ymm0

    # Vector loop over j
    xorq    %rax, %rax
.L_vec_loop1:
    vmovupd (%r15, %rax, 8), %ymm1        # load Z[k][j:j+3]
    vmulpd  %ymm1, %ymm0, %ymm1           # multiply by broadcast Y[i][k]
    vmovupd (%r13, %rax, 8), %ymm2        # load X[i][j:j+3]
    vaddpd  %ymm1, %ymm2, %ymm2           # accumulate
    vmovupd %ymm2, (%r13, %rax, 8)        # store back
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .L_vec_loop1

    # Scalar tail
    movq    %r10, %rax
.L_sca_loop1:
    cmpq    %rsi, %rax
    jge     .L_sca_done1
    vmovsd  (%r15, %rax, 8), %xmm1        # load Z[k][j]
    vmulsd  %xmm3, %xmm1, %xmm1           # multiply by Y[i][k]
    vaddsd  (%r13, %rax, 8), %xmm1, %xmm1 # accumulate
    vmovsd  %xmm1, (%r13, %rax, 8)        # store back
    incq    %rax
    jmp     .L_sca_loop1
.L_sca_done1:

    # Next k
    incq    %rbp
    leaq    (%r15, %rsi, 8), %r15         # r15 += 8*q (q = nj)
    cmpq    %rdx, %rbp                    # r = nk
    jl      .L_k_loop1

    # Next i
    incq    %rbx
    leaq    (%r13, %rsi, 8), %r13         # r13 += 8*q (X row stride)
    leaq    (%r14, %rdx, 8), %r14         # r14 += 8*r (Y row stride)
    cmpq    %rdi, %rbx                    # p = ni
    jl      .L_i_loop1

    # ------------------------------------------------------------------
    # Product 2: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    # p = nj (rsi), r = nm (r8), q = nl (rcx)
    # X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
    # ------------------------------------------------------------------
    movq    72(%rsp), %r13        # X_base = F
    movq    80(%rsp), %r14        # Y_base = C
    movq    88(%rsp), %r12        # Z_base = D
    movq    %rcx, %r10            # q = nl
    andq    $-4, %r10             # r10 = q & -4

    xorq    %rbx, %rbx            # i = 0
.L_i_loop2:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L_zero_vec2:
    vmovupd %ymm0, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .L_zero_vec2
.L_zero_sca2:
    cmpq    %rcx, %rax
    jge     .L_zero_done2
    vmovsd  %xmm0, (%r13, %rax, 8)
    incq    %rax
    jmp     .L_zero_sca2
.L_zero_done2:

    xorq    %rbp, %rbp            # k = 0
    movq    %r12, %r15            # r15 = Z_base
.L_k_loop2:
    vmovsd  (%r14, %rbp, 8), %xmm3
    vbroadcastsd %xmm3, %ymm0

    xorq    %rax, %rax
.L_vec_loop2:
    vmovupd (%r15, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd (%r13, %rax, 8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .L_vec_loop2

    movq    %r10, %rax
.L_sca_loop2:
    cmpq    %rcx, %rax
    jge     .L_sca_done2
    vmovsd  (%r15, %rax, 8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r13, %rax, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rax, 8)
    incq    %rax
    jmp     .L_sca_loop2
.L_sca_done2:

    incq    %rbp
    leaq    (%r15, %rcx, 8), %r15         # r15 += 8*q (q = nl)
    cmpq    %r8, %rbp                     # r = nm
    jl      .L_k_loop2

    incq    %rbx
    leaq    (%r13, %rcx, 8), %r13         # r13 += 8*q
    leaq    (%r14, %r8, 8), %r14          # r14 += 8*r
    cmpq    %rsi, %rbx                    # p = nj
    jl      .L_i_loop2

    # ------------------------------------------------------------------
    # Product 3: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    # p = ni (rdi), r = nj (rsi), q = nl (rcx)
    # X = G (96(%rsp)), Y = E (r9), Z = F (72(%rsp))
    # ------------------------------------------------------------------
    movq    96(%rsp), %r13        # X_base = G
    movq    %r9, %r14             # Y_base = E
    movq    72(%rsp), %r12        # Z_base = F
    movq    %rcx, %r10            # q = nl
    andq    $-4, %r10             # r10 = q & -4

    xorq    %rbx, %rbx            # i = 0
.L_i_loop3:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L_zero_vec3:
    vmovupd %ymm0, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .L_zero_vec3
.L_zero_sca3:
    cmpq    %rcx, %rax
    jge     .L_zero_done3
    vmovsd  %xmm0, (%r13, %rax, 8)
    incq    %rax
    jmp     .L_zero_sca3
.L_zero_done3:

    xorq    %rbp, %rbp            # k = 0
    movq    %r12, %r15            # r15 = Z_base
.L_k_loop3:
    vmovsd  (%r14, %rbp, 8), %xmm3
    vbroadcastsd %xmm3, %ymm0

    xorq    %rax, %rax
.L_vec_loop3:
    vmovupd (%r15, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd (%r13, %rax, 8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .L_vec_loop3

    movq    %r10, %rax
.L_sca_loop3:
    cmpq    %rcx, %rax
    jge     .L_sca_done3
    vmovsd  (%r15, %rax, 8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r13, %rax, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rax, 8)
    incq    %rax
    jmp     .L_sca_loop3
.L_sca_done3:

    incq    %rbp
    leaq    (%r15, %rcx, 8), %r15         # r15 += 8*q (q = nl)
    cmpq    %rsi, %rbp                    # r = nj
    jl      .L_k_loop3

    incq    %rbx
    leaq    (%r13, %rcx, 8), %r13         # r13 += 8*q
    leaq    (%r14, %rsi, 8), %r14         # r14 += 8*r
    cmpq    %rdi, %rbx                    # p = ni
    jl      .L_i_loop3

    # ------------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size mm3, .-mm3
