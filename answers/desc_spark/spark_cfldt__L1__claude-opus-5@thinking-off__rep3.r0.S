    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n
#   rsi = q
#   xmm0 = dx
#   xmm1 = cfl

spark_cfldt:
    # invdx = 1/dx
    vmovsd      %xmm0, %xmm3, %xmm3        # keep dx in xmm3 (not needed later, but harmless)
    vmovsd      .LC_one(%rip), %xmm4, %xmm4
    vdivsd      %xmm0, %xmm4, %xmm4        # xmm4 = 1/dx
    vxorpd      %xmm2, %xmm2, %xmm2        # maxrate = 0
    vmovapd     .LC_absmask(%rip), %xmm5   # abs mask

    testq       %rdi, %rdi
    jle         .Ldone

    xorl        %eax, %eax                 # i = 0

.Lloop:
    # offsets: 0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma
    vmovsd      (%rsi), %xmm6              # rho
    vmovsd      8(%rsi), %xmm7             # u
    vmovsd      32(%rsi), %xmm8            # p
    vmovsd      40(%rsi), %xmm9            # gamma

    vmulsd      %xmm9, %xmm8, %xmm8        # gamma*p
    vdivsd      %xmm6, %xmm8, %xmm8        # gamma*p/rho
    vsqrtsd     %xmm8, %xmm8, %xmm8        # cs
    vandpd      %xmm5, %xmm7, %xmm7        # |u|
    vaddsd      %xmm8, %xmm7, %xmm7        # |u| + cs
    vmulsd      %xmm4, %xmm7, %xmm7        # rate

    vmaxsd      %xmm2, %xmm7, %xmm2        # maxrate = max(rate, maxrate)

    addq        $56, %rsi
    incq        %rax
    cmpq        %rdi, %rax
    jl          .Lloop

.Ldone:
    # if maxrate != 0 -> cfl / maxrate else DBL_MAX
    vxorpd      %xmm0, %xmm0, %xmm0
    vucomisd    %xmm0, %xmm2
    jp          .Lnonzero                  # NaN -> treat as nonzero
    je          .Lzero

.Lnonzero:
    vdivsd      %xmm2, %xmm1, %xmm0
    ret

.Lzero:
    vmovsd      .LC_dblmax(%rip), %xmm0, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section    .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LC_one:
    .quad   0x3ff0000000000000
.LC_dblmax:
    .quad   0x7fefffffffffffff
