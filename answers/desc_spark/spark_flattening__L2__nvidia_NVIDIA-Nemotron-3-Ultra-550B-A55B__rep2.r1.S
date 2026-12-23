.section .text

.macro COMPUTE_F
    # Compute |denom| = |p_{j+2} - p_{j-2}|
    vsubsd %xmm0, %xmm4, %xmm9
    vandpd const_abs_mask(%rip), %xmm9, %xmm9
    vmaxsd %xmm10, %xmm9, %xmm9

    # Compute |Delta_p| = |p_{j+1} - p_{j-1}|
    vsubsd %xmm1, %xmm3, %xmm0
    vandpd const_abs_mask(%rip), %xmm0, %xmm0

    # Compute Z_j = |Delta_p| / (gamma_j * p_j)
    vmulsd %xmm2, %xmm8, %xmm8
    vdivsd %xmm8, %xmm0, %xmm8

    # Compute b_j = |Delta_p| / max(eta, |denom|)
    vdivsd %xmm9, %xmm0, %xmm0

    # Compute a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    vsubsd %xmm0, %xmm14, %xmm0
    vdivsd %xmm11, %xmm0, %xmm0
    vminsd %xmm15, %xmm0, %xmm0
    xorpd %xmm9, %xmm9
    vmaxsd %xmm9, %xmm0, %xmm0

    # Compute f_j_part = min(1, (0.75 - Z_j) / 0.5)
    vsubsd %xmm8, %xmm13, %xmm8
    vdivsd %xmm12, %xmm8, %xmm8
    vminsd %xmm15, %xmm8, %xmm8

    # f_j = max(a_j, f_j_part)
    vmaxsd %xmm0, %xmm8, %xmm8

    # Condition: u_{j+1} < u_{j-1}
    vcmpsd $1, %xmm5, %xmm7, %xmm9
    vblendvpd %xmm9, %xmm8, %xmm15, %xmm0
.endm

.macro ADVANCE_WINDOW
    vmovsd %xmm1, %xmm0
    vmovsd %xmm2, %xmm1
    vmovsd %xmm3, %xmm2
    vmovsd %xmm4, %xmm3
    movsd 200(%r8), %xmm4

    vmovsd %xmm6, %xmm5
    vmovsd %xmm7, %xmm6
    movsd 120(%r8), %xmm7

    movsd 96(%r8), %xmm8

    addq $56, %r8
.endm

.global spark_flattening
.type spark_flattening, @function
spark_flattening:
    .cfi_startproc
    # rdi = n, rsi = q, rdx = flat
    subq $32, %rsp
    .cfi_def_cfa_offset 40

    # Load constants into registers
    movsd const_eta(%rip), %xmm10
    movsd const_0_1(%rip), %xmm11
    movsd const_0_5(%rip), %xmm12
    movsd const_0_75(%rip), %xmm13
    movsd const_0_85(%rip), %xmm14
    movsd const_1(%rip), %xmm15

    # Initialize base pointer for cell j = -1
    leaq 112(%rsi), %r8

    # Load initial window for j = -1
    movsd 32(%rsi), %xmm0      # p_{-3}
    movsd 88(%rsi), %xmm1      # p_{-2}
    movsd 144(%rsi), %xmm2     # p_{-1}
    movsd 200(%rsi), %xmm3     # p_0
    movsd 256(%rsi), %xmm4     # p_1

    movsd 64(%rsi), %xmm5      # u_{-2}
    movsd 120(%rsi), %xmm6     # u_{-1}
    movsd 176(%rsi), %xmm7     # u_0

    movsd 152(%rsi), %xmm8     # gamma_{-1}

    # Compute f_{-1}, store in -24(%rsp)
    COMPUTE_F
    movsd %xmm0, -24(%rsp)

    # Advance window to j=0
    ADVANCE_WINDOW

    # Compute f_0, store in -16(%rsp)
    COMPUTE_F
    movsd %xmm0, -16(%rsp)

    # Advance window to j=1
    ADVANCE_WINDOW

    # Compute f_1, store in -8(%rsp)
    COMPUTE_F
    movsd %xmm0, -8(%rsp)

    # Main loop over i = 0 .. n-1
    xorl %ecx, %ecx             # i = 0
.Lloop:
    movsd -24(%rsp), %xmm0      # f_im1
    movsd -16(%rsp), %xmm1      # f_i
    movsd -8(%rsp), %xmm2       # f_ip1

    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    movsd %xmm0, (%rdx, %rcx, 8)  # flat[i] = min(f_im1, f_i, f_ip1)

    incq %rcx
    cmpq %rdi, %rcx
    jge .Lend

    # Shift f values: f_im1 = f_i, f_i = f_ip1
    movsd %xmm1, -24(%rsp)
    movsd %xmm2, -16(%rsp)

    # Advance window and compute new f_ip1
    ADVANCE_WINDOW
    COMPUTE_F
    movsd %xmm0, -8(%rsp)

    jmp .Lloop

.Lend:
    addq $32, %rsp
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size spark_flattening, .-spark_flattening

.section .rodata
.align 16
const_abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
const_eta:
    .double 1e-99
const_0_1:
    .double 0.1
const_0_5:
    .double 0.5
const_0_75:
    .double 0.75
const_0_85:
    .double 0.85
const_1:
    .double 1.0
