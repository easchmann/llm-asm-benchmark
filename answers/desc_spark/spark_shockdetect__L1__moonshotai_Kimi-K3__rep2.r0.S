# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Cell j (j = -1 .. n) occupies q[7*(j+1) .. 7*(j+1)+6]:
#   +0 density, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e
#
# Rolling evaluation: xmm9 = c[i-1], xmm10 = c[i]; each iteration computes
# c[i+1] (xmm11).  r8 points at cell i-1 (q + 56*i).

    .text
    .p2align 4
    .globl spark_shockdetect
    .type  spark_shockdetect, @function
spark_shockdetect:
    movsd  .LC_half(%rip), %xmm14       # 0.5
    movsd  .LC_negtenth(%rip), %xmm13   # -0.1
    movq   .LC_absmask(%rip), %xmm12    # 0x7fffffffffffffff
    movaps %xmm0, %xmm15                # tiny

    # c[-1] -> xmm9 : sqrt(gamma*p / max(rho, tiny))
    movsd  0(%rsi), %xmm1               # rho[-1]
    movsd  32(%rsi), %xmm2              # p[-1]
    movsd  40(%rsi), %xmm3              # gamma[-1]
    maxsd  %xmm15, %xmm1
    mulsd  %xmm3, %xmm2
    divsd  %xmm1, %xmm2
    sqrtsd %xmm2, %xmm9

    # c[0] -> xmm10
    movsd  56(%rsi), %xmm1              # rho[0]
    movsd  88(%rsi), %xmm2              # p[0]
    movsd  96(%rsi), %xmm3              # gamma[0]
    maxsd  %xmm15, %xmm1
    mulsd  %xmm3, %xmm2
    divsd  %xmm1, %xmm2
    sqrtsd %xmm2, %xmm10

    xorl   %ecx, %ecx                   # i = 0
    movq   %rsi, %r8                    # r8 -> cell i-1

    .p2align 4
.Lloop:
    # c[i+1] -> xmm11
    movsd  112(%r8), %xmm1              # rho[i+1]
    movsd  144(%r8), %xmm2              # p[i+1]
    movsd  152(%r8), %xmm3              # gamma[i+1]
    maxsd  %xmm15, %xmm1
    mulsd  %xmm3, %xmm2
    divsd  %xmm1, %xmm2
    sqrtsd %xmm2, %xmm11

    # pmin = min(p[i-1], p[i], p[i+1]) -> xmm3
    movsd  32(%r8), %xmm3               # p[i-1]
    movsd  88(%r8), %xmm4               # p[i]
    movsd  144(%r8), %xmm5              # p[i+1]
    minsd  %xmm4, %xmm3
    minsd  %xmm5, %xmm3

    # cmin = min(c[i-1], c[i], c[i+1]) -> xmm4
    movaps %xmm9, %xmm4
    minsd  %xmm10, %xmm4
    minsd  %xmm11, %xmm4

    # div = 0.5 * (u[i+1] - u[i-1]) -> xmm5
    movsd  120(%r8), %xmm5              # u[i+1]
    subsd  8(%r8), %xmm5                # u[i+1] - u[i-1]
    mulsd  %xmm14, %xmm5

    # grad = |0.5 * (p[i+1] - p[i-1])| -> xmm6
    movsd  144(%r8), %xmm6
    subsd  32(%r8), %xmm6
    mulsd  %xmm14, %xmm6
    andpd  %xmm12, %xmm6

    # cond1: grad >= 0.5*pmin  <=>  0.5*pmin <= grad
    movaps %xmm3, %xmm7
    mulsd  %xmm14, %xmm7                # 0.5*pmin
    cmplesd %xmm6, %xmm7                # xmm7 = mask1 (ordered, false on NaN)

    # cond2: -(0.1*cmin) >= div  <=>  div <= -0.1*cmin
    mulsd  %xmm13, %xmm4                # -(0.1*cmin)  [(-0.1)*c == -(0.1*c) exactly]
    cmplesd %xmm4, %xmm5                # xmm5 = mask2

    andpd  %xmm7, %xmm5                 # both conditions
    movq   %xmm5, %rax                  # 0 or -1
    negq   %rax                         # 0 or 1
    movq   %rax, (%rdx,%rcx,8)          # shock[i]

    # rotate c values
    movaps %xmm10, %xmm9
    movaps %xmm11, %xmm10

    addq   $56, %r8
    incq   %rcx
    cmpq   %rdi, %rcx
    jb     .Lloop
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5
.LC_negtenth:
    .double -0.1
    .p2align 3
.LC_absmask:
    .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
