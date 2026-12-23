.section .text
.globl mm3
.type mm3, @function
mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space for temporaries (256 bytes)
    subq    $256, %rsp

    # Load stack arguments (after 6 pushes + 256 bytes allocation)
    # Offsets from %rsp: A=312, B=320, F=328, C=336, D=344, G=352
    movq    312(%rsp), %rbx     # A
    movq    320(%rsp), %rbp     # B
    movq    328(%rsp), %r12     # F
    movq    336(%rsp), %r13     # C
    movq    344(%rsp), %r14     # D
    movq    352(%rsp), %r15     # G

    # Registers on entry:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E

    # Precompute strides (multiplied by 8 for byte addressing)
    movq    %rsi, %rax
    salq    $3, %rax
    movq    %rax, 0(%rsp)       # stride_E = nj*8
    movq    %rax, 16(%rsp)      # stride_B = nj*8
    movq    %rax, 56(%rsp)      # stride_E2 = nj*8

    movq    %rdx, %rax
    salq    $3, %rax
    movq    %rax, 8(%rsp)       # stride_A = nk*8

    movq    %rcx, %rax
    salq    $3, %rax
    movq    %rax, 24(%rsp)      # stride_F = nl*8
    movq    %rax, 40(%rsp)      # stride_D = nl*8
    movq    %rax, 48(%rsp)      # stride_G = nl*8
    movq    %rax, 64(%rsp)      # stride_F2 = nl*8

    movq    %r8, %rax
    salq    $3, %rax
    movq    %rax, 32(%rsp)      # stride_C = nm*8

    # Precompute loop bounds rounded down to multiples of 4
    movq    %rsi, %rax
    andq    $-4, %rax
    movq    %rax, 72(%rsp)      # nj4

    movq    %rdx, %rax
    andq    $-4, %rax
    movq    %rax, 80(%rsp)      # nk4

    movq    %rcx, %rax
    andq    $-4, %rax
    movq    %rax, 88(%rsp)      # nl4

    movq    %r8, %rax
    andq    $-4, %rax
    movq    %rax, 96(%rsp)      # nm4

    movq    %rdi, %rax
    andq    $-4, %rax
    movq    %rax, 104(%rsp)     # ni4 (unused but kept for symmetry)

    # ============================================================
    # First multiplication: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # ============================================================
    xorq    %rax, %rax          # i = 0
.L1_i:
    cmpq    %rdi, %rax
    jge     .L1_i_end

    # base_E_i = E + i * stride_E
    movq    0(%rsp), %r10
    imulq   %rax, %r10
    addq    %r9, %r10
    movq    %r10, 112(%rsp)     # base_E_i

    # base_A_i = A + i * stride_A
    movq    8(%rsp), %r11
    imulq   %rax, %r11
    addq    %rbx, %r11
    movq    %r11, 120(%rsp)     # base_A_i

    # Zero row of E
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10
    movq    112(%rsp), %r11
.L1_zero_vec:
    cmpq    72(%rsp), %r10      # nj4
    jge     .L1_zero_vec_end
    vmovupd %ymm0, (%r11, %r10, 8)
    addq    $4, %r10
    jmp     .L1_zero_vec
.L1_zero_vec_end:
.L1_zero_rem:
    cmpq    %rsi, %r10          # nj
    jge     .L1_zero_rem_end
    vmovsd  %xmm0, (%r11, %r10, 8)
    incq    %r10
    jmp     .L1_zero_rem
.L1_zero_rem_end:

    # k loop
    xorq    %r10, %r10
.L1_k:
    cmpq    %rdx, %r10          # nk
    jge     .L1_k_end

    movq    112(%rsp), %rax     # base_E_i
    movq    120(%rsp), %r11     # base_A_i
    vmovsd  (%r11, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # base_B_k = B + k * stride_B
    movq    16(%rsp), %r11
    imulq   %r10, %r11
    addq    %rbp, %r11

    movq    %r10, 188(%rsp)     # save k
    movq    %r11, %r10          # %r10 = base_B_k
    # %rax = base_E_i

    # j vector loop
    xorq    %r11, %r11
.L1_j_vec:
    cmpq    72(%rsp), %r11      # nj4
    jge     .L1_j_vec_end

    vmovupd (%r10, %r11, 8), %ymm1
    vmovupd (%rax, %r11, 8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax, %r11, 8)
    addq    $4, %r11
    jmp     .L1_j_vec
.L1_j_vec_end:

    # j remainder loop
.L1_j_rem:
    cmpq    %rsi, %r11          # nj
    jge     .L1_j_rem_end
    vmovsd  (%r10, %r11, 8), %xmm3
    vmovsd  (%rax, %r11, 8), %xmm4
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax, %r11, 8)
    incq    %r11
    jmp     .L1_j_rem
.L1_j_rem_end:

    movq    188(%rsp), %r10     # restore k
    incq    %r10
    jmp     .L1_k
.L1_k_end:

    incq    %rax
    jmp     .L1_i
.L1_i_end:

    # ============================================================
    # Second multiplication: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # ============================================================
    xorq    %rax, %rax          # i = 0
.L2_i:
    cmpq    %rsi, %rax
    jge     .L2_i_end

    # base_F_i = F + i * stride_F
    movq    24(%rsp), %r10
    imulq   %rax, %r10
    addq    %r12, %r10
    movq    %r10, 136(%rsp)     # base_F_i

    # base_C_i = C + i * stride_C
    movq    32(%rsp), %r11
    imulq   %rax, %r11
    addq    %r13, %r11
    movq    %r11, 144(%rsp)     # base_C_i

    # Zero row of F
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10
    movq    136(%rsp), %r11
.L2_zero_vec:
    cmpq    88(%rsp), %r10      # nl4
    jge     .L2_zero_vec_end
    vmovupd %ymm0, (%r11, %r10, 8)
    addq    $4, %r10
    jmp     .L2_zero_vec
.L2_zero_vec_end:
.L2_zero_rem:
    cmpq    %rcx, %r10          # nl
    jge     .L2_zero_rem_end
    vmovsd  %xmm0, (%r11, %r10, 8)
    incq    %r10
    jmp     .L2_zero_rem
.L2_zero_rem_end:

    # k loop over nm
    xorq    %r10, %r10
.L2_k:
    cmpq    %r8, %r10           # nm
    jge     .L2_k_end

    movq    136(%rsp), %rax     # base_F_i
    movq    144(%rsp), %r11     # base_C_i
    vmovsd  (%r11, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # base_D_k = D + k * stride_D
    movq    40(%rsp), %r11
    imulq   %r10, %r11
    addq    %r14, %r11

    movq    %r10, 188(%rsp)     # save k
    movq    %r11, %r10          # %r10 = base_D_k
    # %rax = base_F_i

    # j vector loop over nl
    xorq    %r11, %r11
.L2_j_vec:
    cmpq    88(%rsp), %r11      # nl4
    jge     .L2_j_vec_end

    vmovupd (%r10, %r11, 8), %ymm1
    vmovupd (%rax, %r11, 8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax, %r11, 8)
    addq    $4, %r11
    jmp     .L2_j_vec
.L2_j_vec_end:

    # j remainder loop
.L2_j_rem:
    cmpq    %rcx, %r11          # nl
    jge     .L2_j_rem_end
    vmovsd  (%r10, %r11, 8), %xmm3
    vmovsd  (%rax, %r11, 8), %xmm4
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax, %r11, 8)
    incq    %r11
    jmp     .L2_j_rem
.L2_j_rem_end:

    movq    188(%rsp), %r10     # restore k
    incq    %r10
    jmp     .L2_k
.L2_k_end:

    incq    %rax
    jmp     .L2_i
.L2_i_end:

    # ============================================================
    # Third multiplication: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # ============================================================
    xorq    %rax, %rax          # i = 0
.L3_i:
    cmpq    %rdi, %rax
    jge     .L3_i_end

    # base_G_i = G + i * stride_G
    movq    48(%rsp), %r10
    imulq   %rax, %r10
    addq    %r15, %r10
    movq    %r10, 160(%rsp)     # base_G_i

    # base_E_i = E + i * stride_E2
    movq    56(%rsp), %r11
    imulq   %rax, %r11
    addq    %r9, %r11
    movq    %r11, 168(%rsp)     # base_E_i2

    # Zero row of G
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10
    movq    160(%rsp), %r11
.L3_zero_vec:
    cmpq    88(%rsp), %r10      # nl4
    jge     .L3_zero_vec_end
    vmovupd %ymm0, (%r11, %r10, 8)
    addq    $4, %r10
    jmp     .L3_zero_vec
.L3_zero_vec_end:
.L3_zero_rem:
    cmpq    %rcx, %r10          # nl
    jge     .L3_zero_rem_end
    vmovsd  %xmm0, (%r11, %r10, 8)
    incq    %r10
    jmp     .L3_zero_rem
.L3_zero_rem_end:

    # k loop over nj
    xorq    %r10, %r10
.L3_k:
    cmpq    %rsi, %r10          # nj
    jge     .L3_k_end

    movq    160(%rsp), %rax     # base_G_i
    movq    168(%rsp), %r11     # base_E_i
    vmovsd  (%r11, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # base_F_k = F + k * stride_F2
    movq    64(%rsp), %r11
    imulq   %r10, %r11
    addq    %r12, %r11

    movq    %r10, 188(%rsp)     # save k
    movq    %r11, %r10          # %r10 = base_F_k
    # %rax = base_G_i

    # j vector loop over nl
    xorq    %r11, %r11
.L3_j_vec:
    cmpq    88(%rsp), %r11      # nl4
    jge     .L3_j_vec_end

    vmovupd (%r10, %r11, 8), %ymm1
    vmovupd (%rax, %r11, 8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax, %r11, 8)
    addq    $4, %r11
    jmp     .L3_j_vec
.L3_j_vec_end:

    # j remainder loop
.L3_j_rem:
    cmpq    %rcx, %r11          # nl
    jge     .L3_j_rem_end
    vmovsd  (%r10, %r11, 8), %xmm3
    vmovsd  (%rax, %r11, 8), %xmm4
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax, %r11, 8)
    incq    %r11
    jmp     .L3_j_rem
.L3_j_rem_end:

    movq    188(%rsp), %r10     # restore k
    incq    %r10
    jmp     .L3_k
.L3_k_end:

    incq    %rax
    jmp     .L3_i
.L3_i_end:

    # Epilogue
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
