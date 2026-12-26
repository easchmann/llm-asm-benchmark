    .text
    .globl spark_shockdetect
    .type   spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q (points at cell -1), xmm0 = tiny, rdx = shock
#
# cell i data begins at q + 56*(i+1) bytes
#   +0 density, +8 u, +16 v, +24 w, +32 pressure, +40 gamma, +48 eint
# For cell i, the stencil cells i-1, i, i+1 live at
#   rsi + 56*i + {0, 56, 112}

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovsd  %xmm0, %xmm15               # tiny
    vmovsd  .Lhalf(%rip),   %xmm12      # 0.5
    vmovsd  .Lmtenth(%rip), %xmm11      # -0.1
    vmovsd  .Labsmask(%rip),%xmm10      # 0x7fffffffffffffff

    xorq    %rcx, %rcx                  # i = 0

.Lloop:
    # ---------------- pressures ----------------
    vmovsd    32(%rsi),  %xmm0          # p(i-1)
    vmovsd    88(%rsi),  %xmm1          # p(i)
    vmovsd   144(%rsi),  %xmm2          # p(i+1)

    vminsd    %xmm1, %xmm0, %xmm3
    vminsd    %xmm2, %xmm3, %xmm3       # pmin

    vsubsd    %xmm0, %xmm2, %xmm4       # p(i+1) - p(i-1)
    vandpd    %xmm10, %xmm4, %xmm4      # |dp|
    vmulsd    %xmm12, %xmm4, %xmm4      # 0.5*|dp|
    vmulsd    %xmm12, %xmm3, %xmm3      # 0.5*pmin

    xorl      %r8d, %r8d                # result = 0

    # condition 1:  0.5*|dp| >= 0.5*pmin
    vcmpsd    $2, %xmm4, %xmm3, %xmm5   # (0.5*pmin) <= (0.5*|dp|)
    vmovmskpd %xmm5, %eax
    testl     $1, %eax
    je        .Lstore

    # ---------------- sound speeds ----------------
    # d = (rho < tiny) ? tiny : rho
    vmovsd      (%rsi),  %xmm5          # rho(i-1)
    vmovsd    56(%rsi),  %xmm6          # rho(i)
    vmovsd   112(%rsi),  %xmm7          # rho(i+1)
    vmaxsd    %xmm15, %xmm5, %xmm5
    vmaxsd    %xmm15, %xmm6, %xmm6
    vmaxsd    %xmm15, %xmm7, %xmm7

    vmovsd    40(%rsi),  %xmm8          # gamma(i-1)
    vmulsd    %xmm0,  %xmm8, %xmm8
    vdivsd    %xmm5,  %xmm8, %xmm8
    vsqrtsd   %xmm8,  %xmm8, %xmm8      # c(i-1)

    vmovsd    96(%rsi),  %xmm9          # gamma(i)
    vmulsd    %xmm1,  %xmm9, %xmm9
    vdivsd    %xmm6,  %xmm9, %xmm9
    vsqrtsd   %xmm9,  %xmm9, %xmm9      # c(i)

    vmovsd   152(%rsi),  %xmm14         # gamma(i+1)
    vmulsd    %xmm2,  %xmm14, %xmm14
    vdivsd    %xmm7,  %xmm14, %xmm14
    vsqrtsd   %xmm14, %xmm14, %xmm14    # c(i+1)

    vminsd    %xmm9,  %xmm8, %xmm8
    vminsd    %xmm14, %xmm8, %xmm8      # cmin

    # condition 2:  0.5*(u(i+1)-u(i-1)) <= -0.1*cmin
    vmovsd      8(%rsi), %xmm5          # u(i-1)
    vmovsd    120(%rsi), %xmm6          # u(i+1)
    vsubsd    %xmm5,  %xmm6, %xmm6
    vmulsd    %xmm12, %xmm6, %xmm6      # 0.5*du
    vmulsd    %xmm11, %xmm8, %xmm8      # -0.1*cmin

    vcmpsd    $2, %xmm8, %xmm6, %xmm7   # (0.5*du) <= (-0.1*cmin)
    vmovmskpd %xmm7, %eax
    andl      $1, %eax
    movl      %eax, %r8d

.Lstore:
    movq      %r8, (%rdx,%rcx,8)
    addq      $56, %rsi
    incq      %rcx
    cmpq      %rdi, %rcx
    jl        .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Lhalf:
    .double 0.5
.Lmtenth:
    .double -0.1
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
