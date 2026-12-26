    .text
    .p2align 4
    .globl spark_shockdetect
    .type  spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
# Cell j (j = -1..n) occupies 7 doubles at byte offset 56*(j+1):
#   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e
spark_shockdetect:
    vmovapd %xmm0, %xmm8             # xmm8  = tiny
    vmovsd  .LC_half(%rip), %xmm9    # xmm9  = 0.5
    vmovsd  .LC_tenth(%rip), %xmm10  # xmm10 = 0.1
    vmovsd  .LC_abs(%rip), %xmm14    # xmm14 = 0x7fffffffffffffff
    vmovsd  .LC_sign(%rip), %xmm15   # xmm15 = 0x8000000000000000

    # c[-1] -> %xmm11   (cell -1 at offset 0)
    vmovsd  32(%rsi), %xmm1          # p
    vmulsd  40(%rsi), %xmm1, %xmm1   # gamma*p
    vmovsd  (%rsi), %xmm2            # rho
    vmaxsd  %xmm8, %xmm2, %xmm2      # max(rho, tiny)
    vdivsd  %xmm2, %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm11

    # c[0] -> %xmm12    (cell 0 at offset 56)
    vmovsd  88(%rsi), %xmm1
    vmulsd  96(%rsi), %xmm1, %xmm1
    vmovsd  56(%rsi), %xmm2
    vmaxsd  %xmm8, %xmm2, %xmm2
    vdivsd  %xmm2, %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm12

    xorl    %ecx, %ecx               # i = 0
    movq    %rsi, %r8                # r8 = &cell[i-1] = q + 56*i
    jmp     .Lcond

    .p2align 4
.Lloop:
    # c[i+1] -> %xmm7   (cell i+1 at r8+112)
    vmovsd  144(%r8), %xmm1          # p[i+1]
    vmulsd  152(%r8), %xmm1, %xmm1   # gamma*p
    vmovsd  112(%r8), %xmm2          # rho[i+1]
    vmaxsd  %xmm8, %xmm2, %xmm2      # max(rho, tiny)
    vdivsd  %xmm2, %xmm1, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7

    vmovsd  32(%r8), %xmm3           # p[i-1]
    vmovsd  88(%r8), %xmm4           # p[i]
    vmovsd  144(%r8), %xmm5          # p[i+1]

    vminsd  %xmm4, %xmm3, %xmm6
    vminsd  %xmm5, %xmm6, %xmm6      # pmin

    vminsd  %xmm12, %xmm11, %xmm2
    vminsd  %xmm7, %xmm2, %xmm2      # cmin

    vmovsd  120(%r8), %xmm0          # u[i+1]
    vsubsd  8(%r8), %xmm0, %xmm0     # u[i+1] - u[i-1]
    vmulsd  %xmm9, %xmm0, %xmm0      # div = 0.5*(u[i+1]-u[i-1])

    vsubsd  %xmm3, %xmm5, %xmm1      # p[i+1] - p[i-1]
    vmulsd  %xmm9, %xmm1, %xmm1
    vandpd  %xmm14, %xmm1, %xmm1     # grad = |0.5*(p[i+1]-p[i-1])|

    vmulsd  %xmm9, %xmm6, %xmm6      # 0.5*pmin
    vcmpsd  $5, %xmm6, %xmm1, %xmm1  # mask: grad >= 0.5*pmin   (NLT)

    vmulsd  %xmm10, %xmm2, %xmm2     # 0.1*cmin
    vxorpd  %xmm15, %xmm2, %xmm2     # -(0.1*cmin)
    vcmpsd  $5, %xmm0, %xmm2, %xmm2  # mask: -(0.1*cmin) >= div (NLT)

    vandpd  %xmm2, %xmm1, %xmm1      # both conditions
    vmovq   %xmm1, %rax
    andq    $1, %rax                 # all-ones -> 1, zero -> 0
    movq    %rax, (%rdx,%rcx,8)      # shock[i]

    vmovapd %xmm12, %xmm11           # c[i-1] <- c[i]
    vmovapd %xmm7, %xmm12            # c[i]   <- c[i+1]

    addq    $56, %r8
    addq    $1, %rcx
.Lcond:
    cmpq    %rdi, %rcx
    jb      .Lloop
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5
.LC_tenth:
    .double 0.1
.LC_abs:
    .quad 0x7fffffffffffffff
.LC_sign:
    .quad 0x8000000000000000

    .section .note.GNU-stack,"",@progbits
