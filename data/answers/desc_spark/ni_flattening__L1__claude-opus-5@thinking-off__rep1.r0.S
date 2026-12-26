    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    leaq    112(%rsi), %rax         # &cell 0 = q + 56*2

    vmovsd  .Lone(%rip), %xmm8
    vxorpd  %xmm9, %xmm9, %xmm9
    vmovsd  .Ltiny(%rip), %xmm10
    vmovsd  .Lc085(%rip), %xmm11
    vmovsd  .Lc010(%rip), %xmm12
    vmovsd  .Lc075(%rip), %xmm13
    vmovsd  .Lc050(%rip), %xmm14
    vmovapd .Labs(%rip), %xmm15

    xorl    %ecx, %ecx

.Lloop:
    vmovsd  88(%rax), %xmm0
    vsubsd  -24(%rax), %xmm0, %xmm0
    vandpd  %xmm15, %xmm0, %xmm0        # d1

    vmovsd  144(%rax), %xmm1
    vsubsd  -80(%rax), %xmm1, %xmm1
    vandpd  %xmm15, %xmm1, %xmm1        # d2

    vmaxsd  %xmm10, %xmm1, %xmm1        # max(d2,1e-99)
    vdivsd  %xmm1, %xmm0, %xmm2         # b

    vmovsd  40(%rax), %xmm3
    vmulsd  32(%rax), %xmm3, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3         # z

    vsubsd  %xmm2, %xmm11, %xmm4        # 0.85 - b
    vdivsd  %xmm12, %xmm4, %xmm4        # / 0.10
    vminsd  %xmm8, %xmm4, %xmm4
    vmaxsd  %xmm9, %xmm4, %xmm4         # a

    vmovapd %xmm8, %xmm5                # f = 1

    vsubsd  %xmm3, %xmm13, %xmm6        # 0.75 - z
    vdivsd  %xmm14, %xmm6, %xmm6        # / 0.50
    vminsd  %xmm8, %xmm6, %xmm6
    vmaxsd  %xmm4, %xmm6, %xmm6

    vmovsd  64(%rax), %xmm7             # u[i+1]
    vcmpltsd 8(%rax), %xmm7, %xmm7      # u[i+1] < u[i]
    vblendvpd %xmm7, %xmm6, %xmm5, %xmm5

    vminsd  %xmm8, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rcx,8)

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lone:   .double 1.0
.Ltiny:  .double 1e-99
.Lc085:  .double 0.85
.Lc010:  .double 0.10
.Lc075:  .double 0.75
.Lc050:  .double 0.50
