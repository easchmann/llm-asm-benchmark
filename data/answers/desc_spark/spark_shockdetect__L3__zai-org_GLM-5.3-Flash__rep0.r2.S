# spark_shockdetect - mark cells lying in a shock.
#
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   %rdi = n, %rsi = q, %xmm0 = tiny, %rcx = shock   (System V, LP64)
#
# q layout: 7 doubles per cell, cell i's field v at q[7*(i+1)+v]:
#   0 density, 1 x-velocity, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 e
# In the loop rsi points at the density of cell i-1 (stride 56 bytes):
#   cell i-1: rho 0,    u 8,    p 32,   gamma 40
#   cell i  : rho 56,           p 88,   gamma 96
#   cell i+1: rho 112,  u 120,  p 144,  gamma 152
#
# shock[i] = 1 iff both:
#   (1) 0.5*|p(i+1) - p(i-1)| >= 0.5*min(p-, p0, p+)
#       <=> |p+ - p-| >= pmin            (doubling both sides is exact)
#   (2) 0.5*(u(i+1) - u(i-1)) <= -0.1*cmin
#       <=> (u+ - u-) <= -0.2*cmin       (exact: fl(0.2) = 2*fl(0.1), *2 exact)
#   c_j = sqrt(gamma_j * p_j / max(rho_j, tiny)), cmin = min(c-, c0, c+)

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

spark_shockdetect:
    movabsq $0xbfc999999999999a, %rax       # bit pattern of -0.2
    movq    %rax, %xmm13                    # xmm13 = -0.2 (low lane)

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    # rsi -> density of cell (i-1)
    movsd   0(%rsi),   %xmm9                # rho(i-1)
    movsd   56(%rsi),  %xmm10               # rho(i)
    movsd   112(%rsi), %xmm11               # rho(i+1)
    movsd   32(%rsi),  %xmm1                # p(i-1)
    movsd   88(%rsi),  %xmm2                # p(i)
    movsd   144(%rsi), %xmm3                # p(i+1)
    movsd   8(%rsi),   %xmm4                # u(i-1)
    movsd   120(%rsi), %xmm5                # u(i+1)
    movsd   40(%rsi),  %xmm6                # gamma(i-1)
    movsd   96(%rsi),  %xmm7                # gamma(i)
    movsd   152(%rsi), %xmm8                # gamma(i+1)

    # pmin = min(p-, p0, p+) -> xmm12
    movsd   %xmm2, %xmm12
    minsd   %xmm1, %xmm12
    minsd   %xmm3, %xmm12

    # sound speeds with effective density max(rho, tiny); then cmin, then rhs
    maxsd   %xmm0, %xmm9
    maxsd   %xmm0, %xmm10
    maxsd   %xmm0, %xmm11
    mulsd   %xmm1, %xmm6                    # gamma(i-1) * p(i-1)
    divsd   %xmm9, %xmm6
    sqrtsd  %xmm6, %xmm6                    # c(i-1)
    mulsd   %xmm2, %xmm7
    divsd   %xmm10, %xmm7
    sqrtsd  %xmm7, %xmm7                    # c(i)
    mulsd   %xmm3, %xmm8
    divsd   %xmm11, %xmm8
    sqrtsd  %xmm8, %xmm8                    # c(i+1)
    minsd   %xmm7, %xmm6
    minsd   %xmm8, %xmm6                    # cmin
    mulsd   %xmm13, %xmm6                   # rhs2 = -0.2 * cmin

    # condition 2 operand: du = u+ - u-
    subsd   %xmm4, %xmm5

    # condition 1 operands: dp = p+ - p-, and -dp = p- - p+
    subsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm1

    # cond1: dp >= pmin  OR  -dp >= pmin   (i.e. |dp| >= pmin)
    comisd  %xmm12, %xmm3                   # flags: dp vs pmin
    setae   %al                             # dp >= pmin
    comisd  %xmm12, %xmm1                   # flags: -dp vs pmin
    setae   %dl                             # -dp >= pmin
    orb     %dl, %al                        # |dp| >= pmin

    # cond2: du <= rhs2
    comisd  %xmm6, %xmm5                    # flags: du vs rhs2
    setbe   %dl                             # du <= -0.2*cmin
    andb    %dl, %al                        # both conditions

    movzbq  %al, %rax
    movq    %rax, (%rcx)                    # shock[i] = 0 or 1

    addq    $8, %rcx
    addq    $56, %rsi
    decq    %rdi
    jne     .Lloop

.Ldone:
    ret

    .size   spark_shockdetect, .-spark_shockdetect

    .section .note.GNU-stack,"",@progbits
