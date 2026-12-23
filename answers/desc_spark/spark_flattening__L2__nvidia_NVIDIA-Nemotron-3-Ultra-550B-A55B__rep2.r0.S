.section .text

.macro COMPUTE_F outreg
    vsubsd %xmm1, %xmm3, %xmm9
    vandpd const_abs_mask(%rip), %xmm9, %xmm9
    vsubsd %xmm0, %xmm4, %xmm10
    vandpd const_abs_mask(%rip), %xmm10, %xmm10
    vmovsd const_eta(%rip), %xmm11
    vmaxsd %xmm11, %xmm10, %xmm10
    vdivsd %xmm10, %xmm9, %xmm10
    vmulsd %xmm2, %xmm8, %xmm11
    vdivsd %xmm11, %xmm9, %xmm11
    vmovsd const_0_85(%rip), %xmm12
    vsubsd %xmm10, %xmm12, %xmm12
    vmovsd const_0_1(%rip), %xmm13
    vdivsd %xmm13, %xmm12, %xmm12
    vmovsd const_1(%rip), %xmm13
    vminsd %xmm13, %xmm12, %xmm12
    vmovsd const_0(%rip), %xmm13
    vmaxsd %xmm13, %xmm12, %xmm12
    vmovsd const_0_75(%rip), %xmm13
    vsubsd %xmm11, %xmm13, %xmm13
    vmovsd const_0_5(%rip), %xmm14
    vdivsd %xmm14, %xmm13, %xmm13
    vmovsd const_1(%rip), %xmm14
    vminsd %xmm14, %xmm13, %xmm13
    vmaxsd %xmm12, %xmm13, %xmm13
    vcmpsd $1, %xmm5, %xmm7, %xmm14
    vmovsd const_1(%rip), %xmm15
    vblendvpd %xmm14, %xmm13, %xmm15, \outreg
.endm

.macro ADVANCE_WINDOW
    vmovsd 200(%r8), %xmm10
    vmovsd 176(%r8), %xmm11
    vmovsd 96(%r8), %xmm12
    vmovsd %xmm1, %xmm0
    vmovsd %xmm2, %xmm1
    vmovsd %xmm3, %xmm2
    vmovsd %xmm4, %xmm3
    vmovsd %xmm10, %xmm4
    vmovsd %xmm6, %xmm5
    vmovsd %xmm7, %xmm6
    vmovsd %xmm11, %xmm7
    vmovsd %xmm12, %xmm8
    addq $56, %r8
.endm

.global spark_flattening
.type spark_flattening, @function
spark_flattening:
    .cfi_startproc
    # rdi = n, rsi = q, rdx = flat
    subq $32, %rsp
    .cfi_def_cfa_offset 40

    # Initialize base pointer for cell j = -1
    leaq 112(%rsi), %r8

    # Load initial window for j = -1
    vmovsd 32(%rsi), %xmm0      # p0 = pressure cell -3
    vmovsd 88(%rsi), %xmm1      # p1 = pressure cell -2
    vmovsd 144(%rsi), %xmm2     # p2 = pressure cell -1
    vmovsd 200(%rsi), %xmm3     # p3 = pressure cell 0
    vmovsd 256(%rsi), %xmm4     # p4 = pressure cell 1

    vmovsd 64(%rsi), %xmm5      # u0 = x-vel cell -2
    vmovsd 120(%rsi), %xmm6     # u1 = x-vel cell -1
    vmovsd 176(%rsi), %xmm7     # u2 = x-vel cell 0

    vmovsd 152(%rsi), %xmm8     # gamma = gamma cell -1

    # Compute f_{-1}, f_0, f_1
    COMPUTE_F %xmm9
    vmovsd %xmm9, -8(%rsp)      # f_im1

    ADVANCE_WINDOW              # advance to j = 0
    COMPUTE_F %xmm9
    vmovsd %xmm9, -16(%rsp)     # f_i

    ADVANCE_WINDOW              # advance to j = 1
    COMPUTE_F %xmm9
    vmovsd %xmm9, -24(%rsp)     # f_ip1

    # Main loop over i = 0 .. n-1
    xorl %ecx, %ecx             # i = 0
.Lloop:
    vmovsd -8(%rsp), %xmm13     # f_im1
    vmovsd -16(%rsp), %xmm14    # f_i
    vmovsd -24(%rsp), %xmm15    # f_ip1

    vminsd %xmm14, %xmm13, %xmm13
    vminsd %xmm15, %xmm13, %xmm13
    vmovsd %xmm13, (%rdx, %rcx, 8)

    incq %rcx
    cmpq %rdi, %rcx
    jge .Lend

    # Shift f values: f_im1 = f_i, f_i = f_ip1
    vmovsd %xmm14, -8(%rsp)
    vmovsd %xmm15, -16(%rsp)

    # Advance window and compute new f_ip1
    ADVANCE_WINDOW
    COMPUTE_F %xmm9
    vmovsd %xmm9, -24(%rsp)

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
const_1:
    .double 1.0
const_0:
    .double 0.0
const_0_85:
    .double 0.85
const_0_1:
    .double 0.1
const_0_75:
    .double 0.75
const_0_5:
    .double 0.5
const_eta:
    .double 1e-99
