    .text
    .globl ni_flattening
    .type   ni_flattening, @function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    # p = q + 56*2 = cell 0
    leaq    112(%rsi), %rax        # p -> cell i (i = 0)
    xorq    %rcx, %rcx             # i = 0

    # constants
    vmovsd  .LC_tiny(%rip),  %xmm8     # 1e-99
    vmovsd  .LC_one(%rip),   %xmm9     # 1.0
    vmovsd  .LC_a_num(%rip), %xmm10    # 0.85
    vmovsd  .LC_inv10(%rip), %xmm11    # 1/0.10 == 10.0
    vmovsd  .LC_f_num(%rip), %xmm12    # 0.75
    vmovsd  .LC_inv50(%rip), %xmm13    # 1/0.50 == 2.0
    vxorpd  %xmm14, %xmm14, %xmm14     # 0.0
    vmovsd  .LC_absmask(%rip), %xmm15  # 0x7fffffffffffffff

.Lloop:
    # dp  = |P(i+1) - P(i-1)|
    vmovsd   88(%rax), %xmm0           # P(i+1) : 56*1 + 8*4 = 56+32 = 88
    vsubsd  -24(%rax), %xmm0, %xmm0    # P(i-1) : -56 + 32 = -24
    vandpd  %xmm15, %xmm0, %xmm0       # dp

    # dp2 = |P(i+2) - P(i-2)|
    vmovsd   144(%rax), %xmm1          # P(i+2) : 112 + 32 = 144
    vsubsd  -80(%rax), %xmm1, %xmm1    # P(i-2) : -112 + 32 = -80
    vandpd  %xmm15, %xmm1, %xmm1       # dp2

    # denom = max(dp2, 1e-99)   (matches  dp2 > 1e-99 ? dp2 : 1e-99)
    vmaxsd  %xmm8, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2        # b = dp / denom

    # z = dp / (gamc(i) * P(i))
    vmovsd  40(%rax), %xmm3            # GAMC(i) : 8*5 = 40
    vmulsd  32(%rax), %xmm3, %xmm3     # * PRES(i)
    vdivsd  %xmm3, %xmm0, %xmm3        # z

    # a = clamp((0.85 - b) * 10, 0, 1)
    vsubsd  %xmm2, %xmm10, %xmm4       # 0.85 - b
    vmulsd  %xmm11, %xmm4, %xmm4       # /0.10
    vminsd  %xmm9,  %xmm4, %xmm4       # min(a, 1.0)
    vmaxsd  %xmm14, %xmm4, %xmm4       # max(a, 0.0)

    # f = 1.0 by default
    vmovapd %xmm9, %xmm5

    # if (VELX(i+1) < VELX(i))
    vmovsd  64(%rax), %xmm6            # VELX(i+1) : 56 + 8 = 64
    vcomisd 8(%rax), %xmm6             # compare with VELX(i)
    jae     .Lstore                    # not below (or unordered) -> keep f = 1

    # fz = min((0.75 - z)*2, 1.0) ; f = max(a, fz)
    vsubsd  %xmm3,  %xmm12, %xmm7      # 0.75 - z
    vmulsd  %xmm13, %xmm7, %xmm7       # /0.50
    vminsd  %xmm9,  %xmm7, %xmm7       # min(fz, 1.0)
    vmaxsd  %xmm7,  %xmm4, %xmm5       # f = max(a, fz)

.Lstore:
    vminsd  %xmm9, %xmm5, %xmm5        # f = min(f, 1.0)
    vmovsd  %xmm5, (%rdx,%rcx,8)

    addq    $56, %rax                  # advance to next cell
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.LC_absmask:
    .quad   0x7fffffffffffffff
.LC_tiny:
    .double 1e-99
.LC_one:
    .double 1.0
.LC_a_num:
    .double 0.85
.LC_inv10:
    .double 10.0
.LC_f_num:
    .double 0.75
.LC_inv50:
    .double 2.0
