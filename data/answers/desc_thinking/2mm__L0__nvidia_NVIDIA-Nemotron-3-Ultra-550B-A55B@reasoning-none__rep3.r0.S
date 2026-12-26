.text
.global mm2
.type mm2, @function

mm2:
    # Prologue: Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %r8  = alpha, %r9  = beta
    # Stack: 16(%rbp)=tmp, 24(%rbp)=A, 32(%rbp)=B, 40(%rbp)=C, 48(%rbp)=D

    # Load stack arguments
    movq    16(%rbp), %r10   # tmp
    movq    24(%rbp), %r11   # A
    movq    32(%rbp), %r12   # B
    movq    40(%rbp), %r13   # C
    movq    48(%rbp), %r14   # D

    # Broadcast alpha and beta to vector registers
    vmovsd  %xmm0, %xmm10    # xmm0 = alpha
    vmovsd  %xmm1, %xmm11    # xmm1 = beta
    vbroadcastsd %xmm10, %ymm10  # ymm10 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm11, %ymm11  # ymm11 = [beta, beta, beta, beta]
    vxorps  %ymm12, %ymm12, %ymm12  # ymm12 = 0.0

    # Save nj for inner loops
    movq    %rsi, %r15       # r15 = nj

    # ============================================================
    # First kernel: tmp = alpha * A * B
    # tmp[ni x nj], A[ni x nk], B[nk x nj]
    # ============================================================
    xorq    %rax, %rax       # i = 0
.loop_i_1:
    cmpq    %rdi, %rax
    jge     .end_loop_i_1

    xorq    %rbx, %rbx       # j = 0
.loop_j_1:
    cmpq    %rsi, %rbx
    jge     .end_loop_j_1

    # Initialize accumulator to zero
    vmovapd %ymm12, %ymm0    # ymm0 = accumulator = 0

    xorq    %rcx, %rcx       # k = 0
    movq    %rdx, %rbp       # save nk in rbp temporarily
.loop_k_1:
    cmpq    %rbp, %rcx
    jge     .end_loop_k_1

    # Load A[i, k] and broadcast to ymm1
    movq    %rax, %r8
    imulq   %rbp, %r8        # i * nk
    addq    %rcx, %r8        # i * nk + k
    vmovsd  (%r11,%r8,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized loop over j (process 4 elements at a time)
    xorq    %r8, %r8         # jj = 0
    movq    %rsi, %r9        # r9 = nj
.loop_jj_1:
    leaq    4(%r8), %r10
    cmpq    %r9, %r10
    jg      .scalar_j_1

    # Load B[k, jj:jj+4]
    movq    %rcx, %r10
    imulq   %rsi, %r10       # k * nj
    addq    %r8, %r10        # k * nj + jj
    vmovupd (%r12,%r10,8), %ymm2

    # FMA: acc += alpha * A_ik * B_kj
    vmulpd  %ymm1, %ymm2, %ymm2
    vfmadd231pd %ymm10, %ymm2, %ymm0

    addq    $4, %r8
    jmp     .loop_jj_1

.scalar_j_1:
    cmpq    %r9, %r8
    jge     .end_loop_k_1

    # Scalar remainder for j
    movq    %rcx, %r10
    imulq   %rsi, %r10
    addq    %r8, %r10
    vmovsd  (%r12,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    jmp     .scalar_j_1

.end_loop_k_1:
    # Store accumulator to tmp[i, j]
    movq    %rax, %rcx
    imulq   %rsi, %rcx       # i * nj
    addq    %rbx, %rcx       # i * nj + j
    vmovsd  %xmm0, (%r10,%rcx,8)

    incq    %rbx
    jmp     .loop_j_1

.end_loop_j_1:
    incq    %rax
    jmp     .loop_i_1

.end_loop_i_1:
    # Restore nk, nl, etc. (rbp was used as temp)
    movq    %rdx, %rbp       # nk (not strictly needed)
    # r15 = nj, r13 = C, r14 = D, rcx = nl (from original %rcx)

    # ============================================================
    # Second kernel: D = beta * D + tmp * C
    # D[ni x nl], tmp[ni x nj], C[nj x nl]
    # ============================================================
    xorq    %rax, %rax       # i = 0
.loop_i_2:
    cmpq    %rdi, %rax
    jge     .end_loop_i_2

    xorq    %rbx, %rbx       # j = 0 (output column index)
.loop_j_2:
    cmpq    %rcx, %rbx       # %rcx = nl
    jge     .end_loop_j_2

    # Load D[i, j] and multiply by beta
    movq    %rax, %r8
    imulq   %rcx, %r8        # i * nl
    addq    %rbx, %r8        # i * nl + j
    vmovsd  (%r14,%r8,8), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0  # D_ij *= beta
    vmovapd %xmm12, %ymm1    # ymm1 = accumulator for tmp*C (low 64 bits used)

    xorq    %rdx, %rdx       # k = 0 (index over nj)
.loop_k_2:
    cmpq    %r15, %rdx       # %r15 = nj
    jge     .end_loop_k_2

    # Load tmp[i, k]
    movq    %rax, %r8
    imulq   %r15, %r8        # i * nj
    addq    %rdx, %r8        # i * nj + k
    vmovsd  (%r10,%r8,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vectorized loop over j (process 4 columns of C at a time)
    xorq    %r8, %r8         # jj = 0
    movq    %rcx, %r9        # r9 = nl
.loop_jj_2:
    leaq    4(%r8), %r10
    cmpq    %r9, %r10
    jg      .scalar_j_2

    # Load C[k, jj:jj+4]
    movq    %rdx, %r10
    imulq   %rcx, %r10       # k * nl
    addq    %r8, %r10        # k * nl + jj
    vmovupd (%r13,%r10,8), %ymm3

    # FMA: acc += tmp_ik * C_kj
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $4, %r8
    jmp     .loop_jj_2

.scalar_j_2:
    cmpq    %r9, %r8
    jge     .end_loop_k_2

    # Scalar remainder
    movq    %rdx, %r10
    imulq   %rcx, %r10
    addq    %r8, %r10
    vmovsd  (%r13,%r10,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    incq    %r8
    jmp     .scalar_j_2

.end_loop_k_2:
    # Add accumulated tmp*C to D_ij
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r8,8)  # Wait, %r8 is loop var, need index
    # Recompute store index
    movq    %rax, %r8
    imulq   %rcx, %r8
    addq    %rbx, %r8
    vmovsd  %xmm0, (%r14,%r8,8)

    incq    %rbx
    jmp     .loop_j_2

.end_loop_j_2:
    incq    %rax
    jmp     .loop_i_2

.end_loop_i_2:
    # Epilogue: Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
