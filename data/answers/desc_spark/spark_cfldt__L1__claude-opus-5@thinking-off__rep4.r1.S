    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

// double spark_cfldt(long n, const double *q, double dx, double cfl)
//   rdi = n
//   rsi = q
//   xmm0 = dx
//   xmm1 = cfl

spark_cfldt:
    vmovsd      .LC_one(%rip), %xmm2
    vdivsd      %xmm0, %xmm2, %xmm2       // xmm2 = 1/dx
    vxorpd      %xmm3, %xmm3, %xmm3       // maxrate = 0
    vmovsd      .LC_absmask(%rip), %xmm4  // abs mask

    testq       %rdi, %rdi
    jle         .Ldone

    xorq        %rax, %rax                // i = 0

.Lloop:
    // offsets: 0 rho, 8 u, 32 p, 40 gamma
    vmovsd      0(%rsi), %xmm5            // rho
    vmovsd      8(%rsi), %xmm6            // u
    vmovsd      32(%rsi), %xmm7           // p
    vmulsd      40(%rsi), %xmm7, %xmm7    // gamma*p
    vdivsd      %xmm5, %xmm7, %xmm7       // gamma*p/rho
    vsqrtsd     %xmm7, %xmm7, %xmm7
    vandpd      %xmm4, %xmm6, %xmm6       // |u|
    vaddsd      %xmm7, %xmm6, %xmm6
    vmulsd      %xmm2, %xmm6, %xmm6       // rate
    vmaxsd      %xmm3, %xmm6, %xmm3       // maxrate = max(maxrate, rate)

    addq        $56, %rsi
    incq        %rax
    cmpq        %rdi, %rax
    jl          .Lloop

.Ldone:
    // if maxrate != 0 then cfl/maxrate else DBL_MAX
    vxorpd      %xmm0, %xmm0, %xmm0
    vucomisd    %xmm0, %xmm3
    je          .Lzero

    vdivsd      %xmm3, %xmm1, %xmm0
    ret

.Lzero:
    vmovsd      .LC_dblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.LC_one:
    .quad 0x3ff0000000000000          // 1.0
.LC_absmask:
    .quad 0x7fffffffffffffff
.LC_dblmax:
    .quad 0x7fefffffffffffff          // DBL_MAX

    .section .note.GNU-stack,"",@progbits
