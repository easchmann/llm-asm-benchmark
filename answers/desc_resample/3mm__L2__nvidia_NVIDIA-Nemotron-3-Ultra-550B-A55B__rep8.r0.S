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

    # Load stack arguments (7th through 12th) into callee-saved registers
    # Stack layout after pushes: return address at 48(%rsp), then args at 56(%rsp) onward
    movq    56(%rsp), %rbx    # A
    movq    64(%rsp), %rbp    # B
    movq    72(%rsp), %r12    # F
    movq    80(%rsp), %r13    # C
    movq    88(%rsp), %r14    # D
    movq    96(%rsp), %r15    # G

    # Save the five size arguments (in rdi, rsi, rdx, rcx, r8) to the stack
    subq    $40, %rsp
    movq    %rdi, 0(%rsp)     # ni
    movq    %rsi, 8(%rsp)     # nj
    movq    %rdx, 16(%rsp)    # nk
    movq    %rcx, 24(%rsp)    # nl
    movq    %r8,  32(%rsp)    # nm
    # r9 = E (already in register)

    # -----------------------------------------------------------------------
    # 1) Compute E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # -----------------------------------------------------------------------
    movq    0(%rsp),  %rdi    # ni
    movq    8(%rsp),  %rsi    # nj
    movq    16(%rsp), %rdx    # nk

    movq    %rsi, %rax
    andq    $-4, %rax
    movq    %rax, %r8         # r8 = nj_vec (multiple of 4)

    xorq    %r10, %r10        # i = 0
.L_i_loop_E:
    cmpq    %rdi, %r10
    jge     .L_i_loop_E_end

    # E_row = E + i * nj
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%r9, %rax, 8), %r11   # r11 = E_row

    # Zero E_row (vector + scalar)
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_E_vec:
    cmpq    %r8, %rax
    jge     .L_zero_E_vec_end
    vmovupd %ymm0, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .L_zero_E_vec
.L_zero_E_vec_end:
    cmpq    %rsi, %rax
    jge     .L_zero_E_end
.L_zero_E_scalar:
    vmovsd  %xmm0, (%r11, %rax, 8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .L_zero_E_scalar
.L_zero_E_end:

    # Loop over k
    xorq    %rcx, %rcx        # k = 0
.L_k_loop_E:
    cmpq    %rdx, %rcx
    jge     .L_k_loop_E_end

    # Load A[i][k] and broadcast
    movq    %r10, %rax
    imulq   %rdx, %rax
    addq    %rcx, %rax
    vmovsd  (%rbx, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized inner loop over j
    xorq    %rax, %rax        # j = 0
.L_j_vec_loop_E:
    cmpq    %r8, %rax
    jge     .L_j_vec_loop_E_end

    # B[k][j:j+3]
    movq    %rcx, %rdi
    imulq   %rsi, %rdi
    addq    %rax, %rdi
    vmovupd (%rbp, %rdi, 8), %ymm2

    # E[i][j:j+3]
    vmovupd (%r11, %rax, 8), %ymm3

    # ymm3 = ymm1 * ymm2 + ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3

    vmovupd %ymm3, (%r11, %rax, 8)

    addq    $4, %rax
    jmp     .L_j_vec_loop_E
.L_j_vec_loop_E_end:

    # Scalar remainder for j
    cmpq    %rsi, %rax
    jge     .L_j_scalar_loop_E_end
.L_j_scalar_loop_E:
    movq    %rcx, %rdi
    imulq   %rsi, %rdi
    addq    %rax, %rdi
    vmovsd  (%rbp, %rdi, 8), %xmm2

    vmovsd  (%r11, %rax, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11, %rax, 8)

    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .L_j_scalar_loop_E
.L_j_scalar_loop_E_end:

    incq    %rcx
    jmp     .L_k_loop_E
.L_k_loop_E_end:

    incq    %r10
    jmp     .L_i_loop_E
.L_i_loop_E_end:

    # -----------------------------------------------------------------------
    # 2) Compute F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # -----------------------------------------------------------------------
    movq    8(%rsp),  %rdi    # nj
    movq    32(%rsp), %rsi    # nm
    movq    24(%rsp), %rdx    # nl

    movq    %rdx, %rax
    andq    $-4, %rax
    movq    %rax, %r8         # r8 = nl_vec

    xorq    %r10, %r10        # j = 0
.L_j_loop_F:
    cmpq    %rdi, %r10
    jge     .L_j_loop_F_end

    # F_row = F + j * nl
    movq    %r10, %rax
    imulq   %rdx, %rax
    leaq    (%r12, %rax, 8), %r11   # r11 = F_row

    # Zero F_row
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_F_vec:
    cmpq    %r8, %rax
    jge     .L_zero_F_vec_end
    vmovupd %ymm0, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .L_zero_F_vec
.L_zero_F_vec_end:
    cmpq    %rdx, %rax
    jge     .L_zero_F_end
.L_zero_F_scalar:
    vmovsd  %xmm0, (%r11, %rax, 8)
    addq    $1, %rax
    cmpq    %rdx, %rax
    jl      .L_zero_F_scalar
.L_zero_F_end:

    # Loop over k
    xorq    %rcx, %rcx        # k = 0
.L_k_loop_F:
    cmpq    %rsi, %rcx
    jge     .L_k_loop_F_end

    # Load C[j][k] and broadcast
    movq    %r10, %rax
    imulq   %rsi, %rax
    addq    %rcx, %rax
    vmovsd  (%r13, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized inner loop over l
    xorq    %rax, %rax        # l = 0
.L_l_vec_loop_F:
    cmpq    %r8, %rax
    jge     .L_l_vec_loop_F_end

    # D[k][l:l+3]
    movq    %rcx, %rdi
    imulq   %rdx, %rdi
    addq    %rax, %rdi
    vmovupd (%r14, %rdi, 8), %ymm2

    # F_row[l:l+3]
    vmovupd (%r11, %rax, 8), %ymm3

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %rax, 8)

    addq    $4, %rax
    jmp     .L_l_vec_loop_F
.L_l_vec_loop_F_end:

    # Scalar remainder for l
    cmpq    %rdx, %rax
    jge     .L_l_scalar_loop_F_end
.L_l_scalar_loop_F:
    movq    %rcx, %rdi
    imulq   %rdx, %rdi
    addq    %rax, %rdi
    vmovsd  (%r14, %rdi, 8), %xmm2

    vmovsd  (%r11, %rax, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11, %rax, 8)

    addq    $1, %rax
    cmpq    %rdx, %rax
    jl      .L_l_scalar_loop_F
.L_l_scalar_loop_F_end:

    incq    %rcx
    jmp     .L_k_loop_F
.L_k_loop_F_end:

    incq    %r10
    jmp     .L_j_loop_F
.L_j_loop_F_end:

    # -----------------------------------------------------------------------
    # 3) Compute G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # -----------------------------------------------------------------------
    movq    0(%rsp),  %rdi    # ni
    movq    8(%rsp),  %rsi    # nj
    movq    24(%rsp), %rdx    # nl

    movq    %rdx, %rax
    andq    $-4, %rax
    movq    %rax, %r8         # r8 = nl_vec

    xorq    %r10, %r10        # i = 0
.L_i_loop_G:
    cmpq    %rdi, %r10
    jge     .L_i_loop_G_end

    # G_row = G + i * nl
    movq    %r10, %rax
    imulq   %rdx, %rax
    leaq    (%r15, %rax, 8), %r11   # r11 = G_row

    # Zero G_row
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_G_vec:
    cmpq    %r8, %rax
    jge     .L_zero_G_vec_end
    vmovupd %ymm0, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .L_zero_G_vec
.L_zero_G_vec_end:
    cmpq    %rdx, %rax
    jge     .L_zero_G_end
.L_zero_G_scalar:
    vmovsd  %xmm0, (%r11, %rax, 8)
    addq    $1, %rax
    cmpq    %rdx, %rax
    jl      .L_zero_G_scalar
.L_zero_G_end:

    # Loop over k
    xorq    %rcx, %rcx        # k = 0
.L_k_loop_G:
    cmpq    %rsi, %rcx
    jge     .L_k_loop_G_end

    # Load E[i][k] and broadcast
    movq    %r10, %rax
    imulq   %rsi, %rax
    addq    %rcx, %rax
    vmovsd  (%r9, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized inner loop over l
    xorq    %rax, %rax        # l = 0
.L_l_vec_loop_G:
    cmpq    %r8, %rax
    jge     .L_l_vec_loop_G_end

    # F[k][l:l+3]
    movq    %rcx, %rdi
    imulq   %rdx, %rdi
    addq    %rax, %rdi
    vmovupd (%r12, %rdi, 8), %ymm2

    # G_row[l:l+3]
    vmovupd (%r11, %rax, 8), %ymm3

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %rax, 8)

    addq    $4, %rax
    jmp     .L_l_vec_loop_G
.L_l_vec_loop_G_end:

    # Scalar remainder for l
    cmpq    %rdx, %rax
    jge     .L_l_scalar_loop_G_end
.L_l_scalar_loop_G:
    movq    %rcx, %rdi
    imulq   %rdx, %rdi
    addq    %rax, %rdi
    vmovsd  (%r12, %rdi, 8), %xmm2

    vmovsd  (%r11, %rax, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11, %rax, 8)

    addq    $1, %rax
    cmpq    %rdx, %rax
    jl      .L_l_scalar_loop_G
.L_l_scalar_loop_G_end:

    incq    %rcx
    jmp     .L_k_loop_G
.L_k_loop_G_end:

    incq    %r10
    jmp     .L_i_loop_G
.L_i_loop_G_end:

    # -----------------------------------------------------------------------
    # Epilogue: restore stack and callee-saved registers
    # -----------------------------------------------------------------------
    addq    $40, %rsp         # remove saved sizes
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
