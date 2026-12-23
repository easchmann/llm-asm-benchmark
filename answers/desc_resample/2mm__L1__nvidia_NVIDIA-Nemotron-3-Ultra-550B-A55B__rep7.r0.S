.section .text
.globl mm2
.type mm2, @function
.p2align 4
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load integer sizes into callee-saved registers
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm2  # alpha
    vbroadcastsd  %xmm1, %ymm3  # beta

    # Load pointers from stack (after 6 pushes, stack args at 56,64,72,80,88)
    movq    56(%rsp), %r8       # tmp
    movq    64(%rsp), %r9       # A
    movq    72(%rsp), %r10      # B
    movq    80(%rsp), %r11      # C
    movq    88(%rsp), %rax      # D (temporary)

    # Spill C and D bases to stack (16 bytes)
    subq    $16, %rsp
    movq    %r11, 8(%rsp)       # save C base
    movq    %rax, (%rsp)        # save D base

    # Precompute vector loop bounds
    movq    %r13, %rax
    andq    $-4, %rax           # nj_vec = nj & -4
    movq    %r15, %rcx
    andq    $-4, %rcx           # nl_vec = nl & -4

    ################################################################
    # First multiplication: tmp = alpha * A * B
    # tmp: ni x nj, A: ni x nk, B: nk x nj
    ################################################################
    xorq    %rbx, %rbx          # i = 0
.loop_i1:
    cmpq    %r12, %rbx
    jge     .end_i1

    # Compute tmp_row = tmp + i * nj * 8
    movq    %rbx, %rdx
    imulq   %r13, %rdx
    salq    $3, %rdx
    addq    %r8, %rdx           # %rdx = tmp_row

    # Compute A_row = A + i * nk * 8
    movq    %rbx, %rdi
    imulq   %r14, %rdi
    salq    $3, %rdi
    addq    %r9, %rdi           # %rdi = A_row

    # Zero tmp row (vectorized)
    xorq    %rsi, %rsi          # j = 0
.zero_vec:
    cmpq    %rax, %rsi
    jge     .zero_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx, %rsi, 8)
    addq    $4, %rsi
    jmp     .zero_vec
.zero_scalar:
    cmpq    %r13, %rsi
    jge     .zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx, %rsi, 8)
    incq    %rsi
    jmp     .zero_scalar
.zero_done:

    # k loop
    xorq    %rbp, %rbp          # k = 0
.loop_k1:
    cmpq    %r14, %rbp
    jge     .end_k1

    # Load A[i][k] and broadcast
    vmovsd  (%rdi, %rbp, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Compute B_row = B + k * nj * 8
    movq    %rbp, %r11
    imulq   %r13, %r11
    salq    $3, %r11
    addq    %r10, %r11          # %r11 = B_row

    # j loop vectorized
    xorq    %rsi, %rsi
.loop_j1_vec:
    cmpq    %rax, %rsi
    jge     .loop_j1_scalar
    vmovupd (%r11, %rsi, 8), %ymm5       # B[k][j]
    vmovupd (%rdx, %rsi, 8), %ymm6       # tmp[i][j]
    vmulpd  %ymm4, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx, %rsi, 8)
    addq    $4, %rsi
    jmp     .loop_j1_vec
.loop_j1_scalar:
    cmpq    %r13, %rsi
    jge     .end_j1
    vmovsd  (%r11, %rsi, 8), %xmm5
    vmovsd  (%rdx, %rsi, 8), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx, %rsi, 8)
    incq    %rsi
    jmp     .loop_j1_scalar
.end_j1:
    incq    %rbp
    jmp     .loop_k1
.end_k1:

    # Scale tmp row by alpha
    xorq    %rsi, %rsi
.scale_vec:
    cmpq    %rax, %rsi
    jge     .scale_scalar
    vmovupd (%rdx, %rsi, 8), %ymm6
    vmulpd  %ymm2, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx, %rsi, 8)
    addq    $4, %rsi
    jmp     .scale_vec
.scale_scalar:
    cmpq    %r13, %rsi
    jge     .scale_done
    vmovsd  (%rdx, %rsi, 8), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx, %rsi, 8)
    incq    %rsi
    jmp     .scale_scalar
.scale_done:

    incq    %rbx
    jmp     .loop_i1
.end_i1:

    ################################################################
    # Second multiplication: D = beta * D + tmp * C
    # D: ni x nl, tmp: ni x nj, C: nj x nl
    ################################################################
    # Reload C and D bases
    movq    (%rsp), %rdi          # D base
    movq    8(%rsp), %r11         # C base

    xorq    %rbx, %rbx            # i = 0
.loop_i2:
    cmpq    %r12, %rbx
    jge     .end_i2

    # D_row = D + i * nl * 8
    movq    %rbx, %rdx
    imulq   %r15, %rdx
    salq    $3, %rdx
    addq    %rdi, %rdx            # %rdx = D_row

    # tmp_row = tmp + i * nj * 8
    movq    %rbx, %r9
    imulq   %r13, %r9
    salq    $3, %r9
    addq    %r8, %r9              # %r9 = tmp_row

    # Scale D row by beta
    xorq    %rsi, %rsi
.scaleD_vec:
    cmpq    %rcx, %rsi
    jge     .scaleD_scalar
    vmovupd (%rdx, %rsi, 8), %ymm6
    vmulpd  %ymm3, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx, %rsi, 8)
    addq    $4, %rsi
    jmp     .scaleD_vec
.scaleD_scalar:
    cmpq    %r15, %rsi
    jge     .scaleD_done
    vmovsd  (%rdx, %rsi, 8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx, %rsi, 8)
    incq    %rsi
    jmp     .scaleD_scalar
.scaleD_done:

    # k loop (over nj)
    xorq    %rbp, %rbp
.loop_k2:
    cmpq    %r13, %rbp
    jge     .end_k2

    # Load tmp[i][k] and broadcast
    vmovsd  (%r9, %rbp, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Compute C_row = C + k * nl * 8
    movq    %rbp, %r10
    imulq   %r15, %r10
    salq    $3, %r10
    addq    %r11, %r10            # %r10 = C_row

    # j loop vectorized
    xorq    %rsi, %rsi
.loop_j2_vec:
    cmpq    %rcx, %rsi
    jge     .loop_j2_scalar
    vmovupd (%r10, %rsi, 8), %ymm5       # C[k][j]
    vmovupd (%rdx, %rsi, 8), %ymm6       # D[i][j]
    vmulpd  %ymm4, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx, %rsi, 8)
    addq    $4, %rsi
    jmp     .loop_j2_vec
.loop_j2_scalar:
    cmpq    %r15, %rsi
    jge     .end_j2
    vmovsd  (%r10, %rsi, 8), %xmm5
    vmovsd  (%rdx, %rsi, 8), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx, %rsi, 8)
    incq    %rsi
    jmp     .loop_j2_scalar
.end_j2:
    incq    %rbp
    jmp     .loop_k2
.end_k2:

    incq    %rbx
    jmp     .loop_i2
.end_i2:

    # Epilogue: restore stack and registers
    addq    $16, %rsp           # remove C and D bases
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
