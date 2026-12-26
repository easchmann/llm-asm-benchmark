    .text
    .globl ni_flattening
    .type  ni_flattening, @function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    # Load constants
    vmovsd  .Lc_one(%rip),   %xmm8      # 1.0
    vmovsd  .Lc_tiny(%rip),  %xmm9      # 1e-99
    vmovsd  .Lc_085(%rip),   %xmm10     # 0.85
    vmovsd  .Lc_inv010(%rip),%xmm11     # 1/0.10 == 10.0
    vmovsd  .Lc_075(%rip),   %xmm12     # 0.75
    vmovsd  .Lc_inv050(%rip),%xmm13     # 1/0.50 == 2.0
    vxorpd  %xmm14, %xmm14, %xmm14      # 0.0
    vmovsd  .Lc_absmask(%rip), %xmm15   # 0x7fffffffffffffff

    xorq    %rcx, %rcx                  # i = 0
    movq    %rsi, %rax                  # running base pointer = q + 56*i

.Lloop:
    # d1 = |p[i+1] - p[i-1]|
    vmovsd  200(%rax), %xmm0
    vsubsd  88(%rax),  %xmm0, %xmm0
    vandpd  %xmm15, %xmm0, %xmm0        # xmm0 = d1

    # d2 = |p[i+2] - p[i-2]|
    vmovsd  256(%rax), %xmm1
    vsubsd  32(%rax),  %xmm1, %xmm1
    vandpd  %xmm15, %xmm1, %xmm1        # xmm1 = d2

    # b = d1 / max(d2, 1e-99)
    vmaxsd  %xmm9, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2         # xmm2 = b

    # z = d1 / (gamma[i] * p[i])
    vmovsd  152(%rax), %xmm3            # gamma[i]
    vmulsd  144(%rax), %xmm3, %xmm3     # gamma[i]*p[i]
    vdivsd  %xmm3, %xmm0, %xmm3         # xmm3 = z

    # a = max(0, min(1, (0.85 - b) * 10))
    vmovapd %xmm10, %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4         # 0.85 - b
    vmulsd  %xmm11, %xmm4, %xmm4        # / 0.10
    vminsd  %xmm8, %xmm4, %xmm4         # min(1, .)
    vmaxsd  %xmm14, %xmm4, %xmm4        # max(0, .)   -> a

    # f = 1
    vmovapd %xmm8, %xmm5

    # candidate = max(a, min(1, (0.75 - z) * 2))
    vmovapd %xmm12, %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6         # 0.75 - z
    vmulsd  %xmm13, %xmm6, %xmm6        # / 0.50
    vminsd  %xmm8, %xmm6, %xmm6         # min(1, .)
    vmaxsd  %xmm4, %xmm6, %xmm6         # max(a, .)

    # if u[i+1] < u[i]  -> f = candidate
    vmovsd  176(%rax), %xmm7            # u[i+1]
    vcmpltsd 120(%rax), %xmm7, %xmm7    # mask = (u[i+1] < u[i])
    vblendvpd %xmm7, %xmm6, %xmm5, %xmm5

    # flat[i] = min(1, f)
    vminsd  %xmm8, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rcx,8)

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.Lc_one:
    .quad 0x3ff0000000000000        # 1.0
.Lc_tiny:
    .quad 0x2b2bff2ee48e0530        # 1e-99
.Lc_085:
    .quad 0x3feb333333333333        # 0.85
.Lc_inv010:
    .quad 0x4024000000000000        # 10.0
.Lc_075:
    .quad 0x3fe8000000000000        # 0.75
.Lc_inv050:
    .quad 0x4000000000000000        # 2.0
.Lc_absmask:
    .quad 0x7fffffffffffffff
