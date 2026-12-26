.section .text

.macro COMPUTE_F
    # Compute |denom| = |p_{j+2} - p_{j-2}|
    vsubsd %xmm0, %xmm4, %xmm9          # xmm9 = p_{j+2} - p_{j-2}
    vandpd const_abs_mask(%rip), %xmm9, %xmm9
    vmaxsd %xmm10, %xmm9, %xmm9         # max(eta, |denom|)

    # Compute |Delta_p| = |p_{j+1} - p_{j-1}|
    vsubsd %xmm1, %xmm3, %xmm0          # xmm0 = p_{j+1} - p_{j-1}
    vandpd const_abs_mask(%rip), %xmm0, %xmm0

    # Compute Z_j = |Delta_p| / (gamma_j * p_j)
    vmulsd %xmm2, %xmm8, %xmm8          # xmm8 = gamma_j * p_j
    vdivsd %xmm8, %xmm0, %xmm8          # xmm8 = Z_j

    # Compute b_j = |Delta_p| / max(eta, |denom|)
    vdivsd %xmm9, %xmm0, %xmm0          # xmm0 = b_j

    # Compute a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    vsubsd %xmm0, %xmm14, %xmm0         # 0.85 - b_j
    vdivsd %xmm11, %xmm0, %xmm0         # / 0.1
    vminsd %xmm15, %xmm0, %xmm0         # min(1, ...)
    vxorpd %xmm9, %xmm9, %xmm9          # zero
    vmaxsd %xmm9, %xmm0, %xmm0          # max(0, ...) -> a_j in xmm0

    # Compute f_j_part = min(1, (0.75 - Z_j) / 0.5)
    vsubsd %xmm8, %xmm13, %xmm8         # 0.75 - Z_j
    vdivsd %xmm12, %xmm8, %xmm8         # / 0.5
    vminsd %xmm15, %xmm8, %xmm8         # min(1, ...) -> f_j_part in xmm8

    # f_j = max(a_j, f_j_part)
    vmaxsd %xmm0, %xmm8, %xmm8          # xmm8 = f_j (if condition true)

    # Condition: u_{j+1} < u_{j-1}
    # u_{j+1} in xmm7, u_{j-1} in xmm5
    vcmpsd $1, %xmm7, %xmm5, %xmm0      # xmm0 = mask (1 if u_{j+1} < u_{j-1})
    # result = (mask & xmm8) | (~mask & xmm15)
    vandpd %xmm0, %xmm8, %xmm8          # xmm8 = f_j & mask
    vandnpd %xmm0, %xmm15, %xmm0        # xmm0 = 1.0 & ~mask
    vorpd %xmm8, %xmm0, %xmm0           # xmm0 = result
.endm

.macro ADVANCE_WINDOW
    vmovapd %xmm1, %xmm0
    vmovapd %xmm2, %xmm1
    vmovapd %xmm3, %xmm2
    vmovapd %xmm4, %xmm3
    vmovsd 200(%r8), %xmm4              # load p_{j+3} (becomes p_{j+2} for new j)

    vmovapd %xmm6, %xmm5
    vmovapd %xmm7, %xmm6
    vmovsd 120(%r8), %xmm7              # load u_{j+2} (becomes u_{j+1} for new j)

    vmovsd 96(%r8), %xmm8               # load gamma_{j+1}

    addq $56, %r8                       # advance to next cell
.endm

.global spark_flattening
.type spark_flattening, @function
spark_flattening:
    .cfi_startproc
    # rdi = n, rsi = q, rdx = flat
    subq $32, %rsp
    .cfi_def_cfa_offset 40

    # Load constants into registers
    vmovsd const_eta(%rip), %xmm10
    vmovsd const_0_1(%rip), %xmm11
    vmovsd const_0_5(%rip), %xmm12
    vmovsd const_0_75(%rip), %xmm13
    vmovsd const_0_85(%rip), %xmm14
    vmovsd const_1(%rip), %xmm15

    # Initialize base pointer for cell j = -1
    leaq 112(%rsi), %r8

    # Load initial window for j = -1
    vmovsd 32(%rsi), %xmm0      # p_{-3}
    vmovsd 88(%rsi), %xmm1      # p_{-2}
    vmovsd 144(%rsi), %xmm2     # p_{-1}
    vmovsd 200(%rsi), %xmm3     # p_0
    vmovsd 256(%rsi), %xmm4     # p_1

    vmovsd 64(%rsi), %xmm5      # u_{-2}
    vmovsd 120(%rsi), %xmm6     # u_{-1}
    vmovsd 176(%rsi), %xmm7     # u_0

    vmovsd 152(%rsi), %xmm8     # gamma_{-1}

    # Compute f_{-1}, store in -24(%rsp)
    COMPUTE_F
    vmovsd %xmm0, -24(%rsp)

    # Advance window to j=0
    ADVANCE_WINDOW

    # Compute f_0, store in -16(%rsp)
    COMPUTE_F
    vmovsd %xmm0, -16(%rsp)

    # Advance window to j=1
    ADVANCE_WINDOW

    # Compute f_1, store in -8(%rsp)
    COMPUTE_F
    vmovsd %xmm0, -8(%rsp)

    # Main loop over i = 0 .. n-1
    xorl %ecx, %ecx             # i = 0
.Lloop:
    # Compute min of f_{i-1}, f_i, f_{i+1} using xmm9 as temporary
    vmovsd -24(%rsp), %xmm9     # f_im1
    vminsd -16(%rsp), %xmm9, %xmm9  # min(f_im1, f_i)
    vminsd -8(%rsp), %xmm9, %xmm9   # min(min, f_ip1)
    vmovsd %xmm9, (%rdx, %rcx, 8)   # flat[i] = min

    incq %rcx
    cmpq %rdi, %rcx
    jge .Lend

    # Shift f values on stack: f_im1 = f_i, f_i = f_ip1
    vmovsd -16(%rsp), %xmm9
    vmovsd %xmm9, -24(%rsp)
    vmovsd -8(%rsp), %xmm9
    vmovsd %xmm9, -16(%rsp)

    # Advance window and compute new f_ip1
    ADVANCE_WINDOW
    COMPUTE_F
    vmovsd %xmm0, -8(%rsp)

    jmp .Lloop

.Lend:
    vzeroupper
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
