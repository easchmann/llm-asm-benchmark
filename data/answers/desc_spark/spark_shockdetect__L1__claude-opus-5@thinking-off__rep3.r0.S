    .text
    .globl spark_shockdetect
    .type  spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Cell i (i = -1 .. n) lives at q + 56*(i+1).
# Per-cell doubles: 0:rho 8:u 16:v 24:w 32:p 40:gamma 48:eint
#
# c[j] = sqrt(gamma[j]*p[j]/max(rho[j],tiny))
# shock[i] = (grad >= 0.5*pmin) && (-(0.1*cmin) >= div)
#
# The loop keeps a sliding window of the three cells it needs, so each
# cell's sound speed is computed exactly once.

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovsd  .Lhalf(%rip), %xmm13        # 0.5
    vmovsd  .Lptone(%rip), %xmm14       # 0.1
    vmovsd  .Labsmask(%rip), %xmm15     # 0x7fffffffffffffff (clear sign)
    vmovsd  .Lsignbit(%rip), %xmm12     # 0x8000000000000000 (flip sign)
    vmovapd %xmm0, %xmm11               # tiny

    movq    %rsi, %rax

    # ---- cell -1 : c, p, u ----
    vmovsd  32(%rax), %xmm2             # p[-1]
    vmovsd  40(%rax), %xmm1             # gamma[-1]
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rax), %xmm6               # rho[-1]
    vmaxsd  %xmm11, %xmm6, %xmm6        # max(rho,tiny)
    vdivsd  %xmm6, %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1         # c[-1]
    vmovsd  8(%rax), %xmm3              # u[-1]

    # ---- cell 0 : c, p ----
    vmovsd  88(%rax), %xmm5             # p[0]
    vmovsd  96(%rax), %xmm4             # gamma[0]
    vmulsd  %xmm5, %xmm4, %xmm4
    vmovsd  56(%rax), %xmm6             # rho[0]
    vmaxsd  %xmm11, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm4, %xmm4
    vsqrtsd %xmm4, %xmm4, %xmm4         # c[0]

    xorl    %ecx, %ecx                  # i = 0
    leaq    112(%rsi), %rax             # -> cell i+1 (cell 1)

    # Loop invariant on entry:
    #   xmm1 = c[i-1], xmm2 = p[i-1], xmm3 = u[i-1]
    #   xmm4 = c[i],   xmm5 = p[i]
    #   rax  = &cell(i+1)
.Lloop:
    # ---- cell i+1 ----
    vmovsd  32(%rax), %xmm8             # p[i+1]
    vmovsd  40(%rax), %xmm7             # gamma[i+1]
    vmulsd  %xmm8, %xmm7, %xmm7
    vmovsd  (%rax), %xmm9               # rho[i+1]
    vmaxsd  %xmm11, %xmm9, %xmm9
    vdivsd  %xmm9, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7         # c[i+1]
    vmovsd  8(%rax), %xmm10             # u[i+1]

    # pmin = min(p[i-1], p[i], p[i+1]) ; cmin = min(c[i-1], c[i], c[i+1])
    vminsd  %xmm5, %xmm2, %xmm6
    vminsd  %xmm8, %xmm6, %xmm6         # pmin
    vminsd  %xmm4, %xmm1, %xmm0
    vminsd  %xmm7, %xmm0, %xmm0         # cmin

    # div = 0.5*(u[i+1]-u[i-1])
    vsubsd  %xmm3, %xmm10, %xmm10
    vmulsd  %xmm13, %xmm10, %xmm10      # div

    # grad = |0.5*(p[i+1]-p[i-1])|
    vsubsd  %xmm2, %xmm8, %xmm9
    vmulsd  %xmm13, %xmm9, %xmm9
    vandpd  %xmm15, %xmm9, %xmm9        # grad

    vmulsd  %xmm13, %xmm6, %xmm6        # 0.5*pmin
    vmulsd  %xmm14, %xmm0, %xmm0        # 0.1*cmin
    vxorpd  %xmm12, %xmm0, %xmm0        # -(0.1*cmin)

    xorl    %r8d, %r8d
    vcomisd %xmm6, %xmm9                # grad >= 0.5*pmin ?
    jb      .Lstore
    vcomisd %xmm10, %xmm0               # -(0.1*cmin) >= div ?
    jb      .Lstore
    movl    $1, %r8d
.Lstore:
    movq    %r8, (%rdx,%rcx,8)

    # ---- slide window: (i-1) <- (i), (i) <- (i+1) ----
    vmovapd %xmm4, %xmm1                # c[i-1] <- c[i]
    vmovapd %xmm5, %xmm2                # p[i-1] <- p[i]
    vmovsd  -48(%rax), %xmm3            # u[i-1] <- u[i]
    vmovapd %xmm7, %xmm4                # c[i]   <- c[i+1]
    vmovapd %xmm8, %xmm5                # p[i]   <- p[i+1]

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
.Lptone:
    .double 0.1
.Labsmask:
    .quad 0x7fffffffffffffff
.Lsignbit:
    .quad 0x8000000000000000

    .section .note.GNU-stack,"",@progbits
