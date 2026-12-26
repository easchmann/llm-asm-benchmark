    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # Stack (after 6 pushes, 48 bytes):
    #   56(%rsp) = B
    #   64(%rsp) = C
    #   72(%rsp) = D
    # alpha=xmm0, beta=xmm1

    movq    56(%rsp), %r10   # B
    movq    64(%rsp), %r11   # C
    movq    72(%rsp), %r12   # D

    # ---- Phase 1: tmp = alpha * (A * B) ----
    # A: ni x nk, B: nk x nj, tmp: ni x nj
    # Row-major: elem(i,j) at i*cols + j

    # Registers for Phase 1:
    #   rbx  = i (row index)
    #   r13  = &tmp[i*nj]
    #   r14  = &A[i*nk]
    #   rbp  = k
    #   r15  = &B[k*nj]
    #   rax  = j (for scalar) or count (for vector)
    #   r9   = nj & ~3 (vector group count for j-loop)
    #   ymm0 = alpha broadcast

    movq    %rsi, %r9        # r9 = nj
    andq    $-4, %r9         # r9 = nj & ~3

    vinsertf128 $1, %xmm0, %xmm0, %ymm0   # broadcast alpha

    xorq    %rbx, %rbx
    leaq    0(%r8), %r13     # tmp row 0
    leaq    0(%r9), %r14     # A row 0

    .Lp1_i:
    cmpq    %rdi, %rbx
    jge     .Lp2_start

    # Zero tmp row i
    leaq    0(%r13), %rax
    movq    %r9, %rcx        # rcx = nj & ~3
    vpxor   %ymm1, %ymm1, %ymm1
    .Lp1_zv:
    testq   %rcx, %rcx
    je      .Lp1_zs
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    sarq    $2, %rcx
    jmp     .Lp1_zv
    .Lp1_zs:
    # Scalar tail
    movq    %rsi, %rcx
    subq    %r9, %rcx
    .Lp1_zss:
    testq   %rcx, %rcx
    je      .Lp1_zd
    movl    $0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jmp     .Lp1_zss
    .Lp1_zd:

    # k-loop
    xorq    %rbp, %rbp
    leaq    0(%r10), %r15    # B row 0

    .Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_ni

    # s = alpha * A[i][k]
    movsd   (%r14, %rbp, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %xmm2, %ymm2   # broadcast s

    # j-loop: tmp[i][j] += s * B[k][j]
    leaq    0(%r13), %rax    # tmp row i
    leaq    0(%r15), %rcx    # B row k
    movq    %r9, %r11        # r11 = nj & ~3 (vector groups)
    .Lp1_jv:
    testq   %r11, %r11
    je      .Lp1_js
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rax), %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    addq    $32, %rcx
    sarq    $2, %r11
    jmp     .Lp1_jv
    .Lp1_js:
    movq    %rsi, %r11
    subq    %r9, %r11        # scalar j count
    .Lp1_jss:
    testq   %r11, %r11
    je      .Lp1_kd
    movsd   (%rcx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r11
    jmp     .Lp1_jss
    .Lp1_kd:

    # Next k
    addq    %rsi, %r15       # B row k+1: advance by nj*8
    incq    %rbp
    jmp     .Lp1_k

    .Lp1_ni:
    # Next i
    addq    %rsi, %r13       # tmp row i+1: advance by nj*8
    addq    %rdx, %r14       # A row i+1: advance by nk*8
    incq    %rbx
    jmp     .Lp1_i

    # ---- Phase 2: D = beta * D + (tmp * C) ----
    # tmp: ni x nj, C: nj x nl, D: ni x nl
    .Lp2_start:
    # Registers for Phase 2:
    #   rbx  = i
    #   r13  = &tmp[i*nj]
    #   r14  = &D[i*nl]
    #   rbp  = j (row of C)
    #   r15  = &C[j*nl]
    #   rax  = l (col index for D/C)
    #   r9   = nl & ~3
    #   ymm1 = beta broadcast (we'll set it)

    movq    %rcx, %r9        # r9 = nl
    andq    $-4, %r9         # r9 = nl & ~3

    # Broadcast beta
    vinsertf128 $1, %xmm1, %xmm1, %ymm1   # but this clobbers ymm1... we used ymm1 for zero. OK, phase 1 is done.

    # Reset r13 to tmp row 0, r14 to D row 0
    leaq    0(%r8), %r13     # tmp row 0
    leaq    0(%r12), %r14    # D row 0
    xorq    %rbx, %rbx

    .Lp2_i:
    cmpq    %rdi, %rbx
    jge     .Ldone

    # Scale D row by beta
    leaq    0(%r14), %rax    # D row i
    movq    %r9, %rcx        # rcx = nl & ~3
    .Lp2_sv:
    testq   %rcx, %rcx
    je      .Lp2_ss
    vmulpd  (%rax), %ymm1, %ymm1  # wait, ymm1 has beta, but we're using it as destination too? No.
    # ymm1 = beta. We want D = beta * D.
    # vmulpd (%rax), %ymm1, %ymm1 would put result in ymm1, but we want to store to (%rax).
    # Let me use a temp ymm.
    # ymm3 as temp
    .Lp2_sv2:
    vmulpd  (%rax), %ymm1, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    sarq    $2, %rcx
    testq   %rcx, %rcx
    jne     .Lp2_sv2
    .Lp2_ss:
    movq    %rcx, %rax       # wait, rcx was nl & ~3. I need the original nl.
    # I lost the scalar count. Let me save it.
    # Let me redo: save nl for scalar tail.

    # This is getting messy. Let me restart phase 2 with saved values.

    # Actually, I'll just reload nl from where? I don't have it. Let me save it earlier.

    # I think I need to be more careful. Let me write the final version.

    ret
    .size mm2, .-mm2
