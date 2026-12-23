    .text
    .globl spark_shockdetect
    .type  spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q (base = cell -1), xmm0 = tiny, rdx = shock
#
# cell layout (7 doubles): 0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma, 48 eint
# r8 = q + 56*i :  cell i-1 at 0(%r8), cell i at 56(%r8), cell i+1 at 112(%r8)

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovapd %xmm0, %xmm15              # tiny
    vmovsd  .Lhalf(%rip), %xmm13       # 0.5
    vmovsd  .Lmtenth(%rip), %xmm14     # -0.1
    vmovapd .Labsmask(%rip), %xmm9     # abs mask

    xorq    %rcx, %rcx                 # i = 0
    movq    %rsi, %r8                  # &cell(-1)

    # c(-1) = sqrt(gamma*p/max(rho,tiny))
    vmovsd    0(%r8), %xmm1
    vmovsd   32(%r8), %xmm2
    vmovsd   40(%r8), %xmm3
    vmaxsd   %xmm1, %xmm15, %xmm4
    vmulsd   %xmm3, %xmm2, %xmm2
    vdivsd   %xmm4, %xmm2, %xmm2
    vsqrtsd  %xmm2, %xmm2, %xmm10      # cm

    # c(0)
    vmovsd   56(%r8), %xmm1
    vmovsd   88(%r8), %xmm2
    vmovsd   96(%r8), %xmm3
    vmaxsd   %xmm1, %xmm15, %xmm4
    vmulsd   %xmm3, %xmm2, %xmm2
    vdivsd   %xmm4, %xmm2, %xmm2
    vsqrtsd  %xmm2, %xmm2, %xmm11      # c0

.Lloop:
    # c(i+1)
    vmovsd  112(%r8), %xmm1
    vmovsd  144(%r8), %xmm2
    vmovsd  152(%r8), %xmm3
    vmaxsd   %xmm1, %xmm15, %xmm4
    vmulsd   %xmm3, %xmm2, %xmm2
    vdivsd   %xmm4, %xmm2, %xmm2
    vsqrtsd  %xmm2, %xmm2, %xmm12      # cp

    xorl    %eax, %eax

    # ---- condition 1: 0.5*|p(i+1)-p(i-1)| >= 0.5*min(p) ----
    vmovsd   32(%r8), %xmm5            # p(i-1)
    vmovsd   88(%r8), %xmm6            # p(i)
    vmovsd  144(%r8), %xmm7            # p(i+1)

    vsubsd   %xmm5, %xmm7, %xmm0
    vandpd   %xmm9, %xmm0, %xmm0
    vmulsd   %xmm13, %xmm0, %xmm0      # 0.5*|dp|

    vminsd   %xmm6, %xmm5, %xmm1
    vminsd   %xmm7, %xmm1, %xmm1
    vmulsd   %xmm13, %xmm1, %xmm1      # 0.5*pmin

    vcomisd  %xmm1, %xmm0
    jb      .Lstore

    # ---- condition 2: 0.5*(u(i+1)-u(i-1)) <= -0.1*min(c) ----
    vmovsd    8(%r8), %xmm5            # u(i-1)
    vmovsd  120(%r8), %xmm7            # u(i+1)
    vsubsd   %xmm5, %xmm7, %xmm0
    vmulsd   %xmm13, %xmm0, %xmm0      # 0.5*du

    vminsd   %xmm11, %xmm10, %xmm1
    vminsd   %xmm12, %xmm1, %xmm1      # cmin
    vmulsd   %xmm14, %xmm1, %xmm1      # -0.1*cmin

    vcomisd  %xmm0, %xmm1
    jb      .Lstore
    movl    $1, %eax

.Lstore:
    movq    %rax, (%rdx,%rcx,8)
    vmovapd %xmm11, %xmm10             # c(i-1) <- c(i)
    vmovapd %xmm12, %xmm11             # c(i)   <- c(i+1)
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lmtenth:
    .double -0.1

    .section .note.GNU-stack,"",@progbits
