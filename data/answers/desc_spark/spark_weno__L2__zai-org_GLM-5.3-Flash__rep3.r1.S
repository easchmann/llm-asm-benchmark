# ---------------------------------------------------------------------------
# spark_weno : WENO-Z reconstruction (5th order), one cell at a time,
#              applied independently to each of the 7 primitive variables.
#
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
#
# System V AMD64: rdi=n  rsi=q  rdx=flat  xmm0=smalldens  xmm1=smallpres
#                 rcx=qm  r8=qp
# Uses only SSE2 scalar double instructions.
# ---------------------------------------------------------------------------
    .text
    .globl  spark_weno
    .type   spark_weno, @function

spark_weno:
    sub     $16, %rsp
    movsd   %xmm0, (%rsp)               # spill smalldens
    movsd   %xmm1, 8(%rsp)              # spill smallpres
    mov     %rdi, %r10                  # r10 = n
    lea     (%rdx,%r10,8), %rdi         # rdi = flat + 8*n (loop end)

# ---------------------------------------------------------------- main loop
.Lcell:
    xor     %r9d, %r9d                  # v = 0

.Lvar:
    # a=q[i-2], b=q[i-1], c=q[i], d=q[i+1], e=q[i+2] for variable v
    movsd     (%rsi,%r9,8), %xmm0       # a
    movsd   56(%rsi,%r9,8), %xmm1       # b
    movsd  112(%rsi,%r9,8), %xmm2       # c
    movsd  168(%rsi,%r9,8), %xmm3       # d
    movsd  224(%rsi,%r9,8), %xmm4       # e

    # ---- beta1 = 13/12*(a-2b+c)^2 + 1/4*(a-4b+3c)^2      -> xmm8
    movsd  %xmm1, %xmm5
    addsd  %xmm1, %xmm5                 # 2b
    movsd  %xmm0, %xmm6
    subsd  %xmm5, %xmm6                 # a-2b
    addsd  %xmm2, %xmm6                 # (a-2b+c)
    addsd  %xmm5, %xmm5                 # 4b
    movsd  %xmm0, %xmm7
    subsd  %xmm5, %xmm7                 # a-4b
    movsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5                 # 3c
    addsd  %xmm7, %xmm5                 # (a-4b+3c)
    mulsd  %xmm6, %xmm6
    mulsd  %xmm5, %xmm5
    movsd  %xmm6, %xmm8
    mulsd  .LC_13_12(%rip), %xmm8
    mulsd  .LC_quarter(%rip), %xmm5
    addsd  %xmm5, %xmm8                 # beta1

    # ---- beta2 = 13/12*(b-2c+d)^2 + 1/4*(b-d)^2          -> xmm9
    movsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5                 # 2c
    movsd  %xmm1, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm3, %xmm6                 # (b-2c+d)
    movsd  %xmm1, %xmm7
    subsd  %xmm3, %xmm7                 # (b-d)
    mulsd  %xmm6, %xmm6
    mulsd  %xmm7, %xmm7
    movsd  %xmm6, %xmm9
    mulsd  .LC_13_12(%rip), %xmm9
    mulsd  .LC_quarter(%rip), %xmm7
    addsd  %xmm7, %xmm9                 # beta2

    # ---- beta3 = 13/12*(c-2d+e)^2 + 1/4*(3c-4d+e)^2      -> xmm10
    movsd  %xmm3, %xmm5
    addsd  %xmm3, %xmm5                 # 2d
    movsd  %xmm2, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm4, %xmm6                 # (c-2d+e)
    addsd  %xmm5, %xmm5                 # 4d
    movsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7                 # 3c
    subsd  %xmm5, %xmm7                 # 3c-4d
    addsd  %xmm4, %xmm7                 # (3c-4d+e)
    mulsd  %xmm6, %xmm6
    mulsd  %xmm7, %xmm7
    movsd  %xmm6, %xmm10
    mulsd  .LC_13_12(%rip), %xmm10
    mulsd  .LC_quarter(%rip), %xmm7
    addsd  %xmm7, %xmm10                # beta3

    # ---- tau5 = |beta1 - beta3|                          -> xmm11
    movsd  %xmm8, %xmm11
    subsd  %xmm10, %xmm11
    andpd  .LC_absmask(%rip), %xmm11

    # ---- candidates:  P1 -> xmm5, M1 -> xmm6
    movsd  %xmm0, %xmm5
    mulsd  .LC_third(%rip), %xmm5       # a/3
    movsd  %xmm1, %xmm6
    mulsd  .LC_7_6(%rip), %xmm6         # 7b/6
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .LC_11_6(%rip), %xmm6        # 11c/6
    addsd  %xmm6, %xmm5                 # P1

    movsd  %xmm1, %xmm6
    mulsd  .LC_5_6(%rip), %xmm6         # 5b/6
    movsd  %xmm0, %xmm7
    mulsd  .LC_1_6(%rip), %xmm7         # a/6
    subsd  %xmm7, %xmm6
    movsd  %xmm2, %xmm7
    mulsd  .LC_third(%rip), %xmm7       # c/3
    addsd  %xmm7, %xmm6                 # M1

    #                    P2 -> xmm0,  M2 -> xmm1
    movsd  %xmm1, %xmm7
    mulsd  .LC_1_6(%rip), %xmm7         # b/6
    movsd  %xmm2, %xmm0
    mulsd  .LC_5_6(%rip), %xmm0         # 5c/6
    subsd  %xmm7, %xmm0
    movsd  %xmm3, %xmm7
    mulsd  .LC_third(%rip), %xmm7       # d/3
    addsd  %xmm7, %xmm0                 # P2

    mulsd  .LC_third(%rip), %xmm1       # b/3
    movsd  %xmm2, %xmm7
    mulsd  .LC_5_6(%rip), %xmm7         # 5c/6
    addsd  %xmm7, %xmm1
    movsd  %xmm3, %xmm7
    mulsd  .LC_1_6(%rip), %xmm7         # d/6
    subsd  %xmm7, %xmm1                 # M2

    #                    M3 -> xmm12,  P3 -> xmm13
    movsd  %xmm2, %xmm12
    mulsd  .LC_11_6(%rip), %xmm12       # 11c/6
    movsd  %xmm3, %xmm7
    mulsd  .LC_7_6(%rip), %xmm7         # 7d/6
    subsd  %xmm7, %xmm12
    movsd  %xmm4, %xmm7
    mulsd  .LC_third(%rip), %xmm7       # e/3
    addsd  %xmm7, %xmm12                # M3

    movsd  %xmm2, %xmm13
    mulsd  .LC_third(%rip), %xmm13      # c/3
    movsd  %xmm3, %xmm7
    mulsd  .LC_5_6(%rip), %xmm7         # 5d/6
    addsd  %xmm7, %xmm13
    movsd  %xmm4, %xmm7
    mulsd  .LC_1_6(%rip), %xmm7         # e/6
    subsd  %xmm7, %xmm13                # P3

    # ---------------------------------------------------------- weights
    # s1 = 1 + tau5/(beta1+eps);  a1p = 0.1*s1 -> xmm15, a1m = 0.3*s1 -> xmm4
    movsd  %xmm11, %xmm14               # tau5
    movsd  %xmm8, %xmm3                 # beta1
    addsd  .LC_eps(%rip), %xmm3
    divsd  %xmm3, %xmm14
    addsd  .LC_one(%rip), %xmm14
    movsd  %xmm14, %xmm15
    mulsd  .LC_pt1(%rip), %xmm15        # alpha1+
    movsd  %xmm14, %xmm4
    mulsd  .LC_pt3(%rip), %xmm4         # alpha1-

    # s2 = 1 + tau5/(beta2+eps);  alpha2+ = alpha2- = 0.6*s2 -> xmm14
    movsd  %xmm11, %xmm14               # reload tau5 (xmm14 holds s1 here)
    movsd  %xmm9, %xmm3                 # beta2
    addsd  .LC_eps(%rip), %xmm3
    divsd  %xmm3, %xmm14
    addsd  .LC_one(%rip), %xmm14
    mulsd  .LC_pt6(%rip), %xmm14        # alpha2

    # s3 = 1 + tau5/(beta3+eps);  alpha3+ = 0.3*s3 -> xmm8, alpha3- = 0.1*s3 -> xmm9
    movsd  %xmm11, %xmm7                # tau5
    movsd  %xmm10, %xmm3                # beta3
    addsd  .LC_eps(%rip), %xmm3
    divsd  %xmm3, %xmm7
    addsd  .LC_one(%rip), %xmm7
    movsd  %xmm7, %xmm8
    mulsd  .LC_pt3(%rip), %xmm8         # alpha3+
    movsd  %xmm7, %xmm9
    mulsd  .LC_pt1(%rip), %xmm9         # alpha3-

    # ---- normalizers:  S+ -> xmm3,  S- -> xmm7
    movsd  %xmm15, %xmm3                # alpha1+
    addsd  %xmm14, %xmm3                # + alpha2
    addsd  %xmm8,  %xmm3                # + alpha3+
    movsd  %xmm4,  %xmm7                # alpha1-
    addsd  %xmm14, %xmm7                # + alpha2
    addsd  %xmm9,  %xmm7                # + alpha3-

    # ---- right-face candidate  sum_k omega+_k P_k -> xmm10
    divsd  %xmm3, %xmm15                # omega1+
    mulsd  %xmm5, %xmm15                # * P1
    movsd  %xmm15, %xmm10
    movsd  %xmm14, %xmm15
    divsd  %xmm3, %xmm15                # omega2+
    mulsd  %xmm0, %xmm15                # * P2
    addsd  %xmm15, %xmm10
    divsd  %xmm3, %xmm8                 # omega3+
    mulsd  %xmm13, %xmm8                # * P3
    addsd  %xmm8, %xmm10

    # ---- left-face candidate   sum_k omega-_k M_k -> xmm15
    divsd  %xmm7, %xmm4                 # omega1-
    mulsd  %xmm6, %xmm4                 # * M1
    movsd  %xmm4, %xmm15
    divsd  %xmm7, %xmm14                # omega2-
    mulsd  %xmm1, %xmm14                # * M2
    addsd  %xmm14, %xmm15
    divsd  %xmm7, %xmm9                 # omega3-
    mulsd  %xmm12, %xmm9                # * M3
    addsd  %xmm9, %xmm15

    # ---- blend with flatness indicator f and cell value q_i
    movsd  (%rdx), %xmm14               # f = flat[i]
    movsd  .LC_one(%rip), %xmm11
    subsd  %xmm14, %xmm11               # 1 - f
    mulsd  %xmm14, %xmm10               # f * cand+
    movsd  %xmm11, %xmm8
    mulsd  %xmm2, %xmm8                 # (1-f) * q_i
    addsd  %xmm8, %xmm10                # u+
    mulsd  %xmm14, %xmm15               # f * cand-
    movsd  %xmm11, %xmm8
    mulsd  %xmm2, %xmm8
    addsd  %xmm8, %xmm15                # u-

    # ---- limiter: if (u+ - q_i)*(q_i - u-) <= 0 then u+ = u- = q_i
    movsd  %xmm10, %xmm8
    subsd  %xmm2, %xmm8                 # u+ - q_i
    movsd  %xmm2,  %xmm4
    subsd  %xmm15, %xmm4                # q_i - u-
    mulsd  %xmm4, %xmm8
    xorpd  %xmm4, %xmm4
    comisd %xmm4, %xmm8                 # product compared with 0
    ja     .Lkeep                       # product > 0 -> keep WENO value
    movsd  %xmm2, %xmm10
    movsd  %xmm2, %xmm15
.Lkeep:
    movsd  %xmm10, (%r8,%r9,8)          # qp[7*i+v] = u+
    movsd  %xmm15, (%rcx,%r9,8)         # qm[7*i+v] = u-

    add    $1, %r9
    cmp    $7, %r9
    jb     .Lvar

    add    $56, %rsi                    # next cell in q, qp, qm, flat
    add    $56, %r8
    add    $56, %rcx
    add    $8,  %rdx
    cmp    %rdi, %rdx
    jb     .Lcell

# --------------------------------------------------- density/pressure floors
    movsd  (%rsp), %xmm0                # smalldens
    movsd  8(%rsp), %xmm1               # smallpres
    mov    %r10, %r11
    imul   $56, %r11, %r11              # r11 = 56*n
    sub    %r11, %r8                    # r8  = qp base
    sub    %r11, %rcx                   # rcx = qm base
    xor    %r9d, %r9d
.Lclamp:
    movsd  (%r8), %xmm2
    maxsd  %xmm0, %xmm2
    movsd  %xmm2, (%r8)
    movsd  32(%r8), %xmm2
    maxsd  %xmm1, %xmm2
    movsd  %xmm2, 32(%r8)
    movsd  (%rcx), %xmm2
    maxsd  %xmm0, %xmm2
    movsd  %xmm2, (%rcx)
    movsd  32(%rcx), %xmm2
    maxsd  %xmm1, %xmm2
    movsd  %xmm2, 32(%rcx)
    add    $56, %r8
    add    $56, %rcx
    add    $1, %r9
    cmp    %r10, %r9
    jb     .Lclamp

    add    $16, %rsp
    ret

    .size spark_weno, .-spark_weno

# ------------------------------------------------------------- constants
    .section .rodata
    .align 16
.LC_third:    .double 0.3333333333333333    # 1/3
.LC_7_6:      .double 1.1666666666666667    # 7/6
.LC_11_6:     .double 1.8333333333333333    # 11/6
.LC_5_6:      .double 0.8333333333333333    # 5/6
.LC_1_6:      .double 0.16666666666666666   # 1/6
.LC_13_12:    .double 1.0833333333333333    # 13/12
.LC_quarter:  .double 0.25
.LC_one:      .double 1.0
.LC_eps:      .double 1.0e-36
.LC_pt1:      .double 0.1                   # gamma+_1, gamma-_3
.LC_pt6:      .double 0.6                   # gamma+_2, gamma-_2
.LC_pt3:      .double 0.3                   # gamma+_3, gamma-_1
.LC_absmask:  .quad 0x7fffffffffffffff      # |x| mask for andpd
