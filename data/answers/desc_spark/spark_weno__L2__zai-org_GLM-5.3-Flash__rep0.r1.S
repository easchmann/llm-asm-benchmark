# spark_weno: WENO-Z reconstruction of the 7 primitive variables for n cells.
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
# System V AMD64: rdi = n, rsi = q, rdx = flat, xmm0 = smalldens,
#                 xmm1 = smallpres, rcx = qm, r8 = qp

    .section .rodata
    .align 16
.Labsmask:                       # absolute value mask
    .quad 0x7fffffffffffffff
    .quad 0
.Lone:
    .double 1.0
.Leps:
    .double 1e-36
.Lc2:
    .double 2.0
.Lc3:
    .double 3.0
.Lc4:
    .double 4.0
.Lc13:                           # 1/3
    .double 0.3333333333333333
.Lc16:                           # 1/6
    .double 0.16666666666666666
.Lc56:                           # 5/6
    .double 0.8333333333333334
.Lc76:                           # 7/6
    .double 1.1666666666666667
.Lc116:                          # 11/6
    .double 1.8333333333333333
.Lc1312:                         # 13/12
    .double 1.0833333333333333
.Lc14:                           # 1/4
    .double 0.25
.Lg1:                            # gamma+1 = 0.1 (also gamma-3)
    .double 0.1
.Lg2:                            # gamma+2 = gamma-2 = 0.6
    .double 0.6
.Lg3:                            # gamma+3 = 0.3 (also gamma-1)
    .double 0.3

    .text
    .globl spark_weno
    .type  spark_weno, @function
    .p2align 4
spark_weno:
    movsd   %xmm0, %xmm14            # xmm14 = smalldens
    movsd   %xmm1, %xmm15            # xmm15 = smallpres
    mov     %rdi, %r9                # cell counter
    test    %r9, %r9
    je      .Ldone

    # rsi -> q_{i-2} (byte base of the 5-cell stencil, variable range),
    # rdx -> flat[i], rcx -> qm[7*i], r8 -> qp[7*i]
.Lcell:
    xor     %r10d, %r10d             # variable index v = 0..6
.Lvar:
    # load q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} for variable v
    movsd   0(%rsi,%r10,8), %xmm0
    movsd   56(%rsi,%r10,8), %xmm1
    movsd   112(%rsi,%r10,8), %xmm2
    movsd   168(%rsi,%r10,8), %xmm3
    movsd   224(%rsi,%r10,8), %xmm4

    # ---- beta1 = 13/12*(qmm - 2qm_ + q0)^2 + 1/4*(qmm - 4qm_ + 3q0)^2
    movsd   %xmm1, %xmm5
    mulsd   .Lc2(%rip), %xmm5        # 2*q_{i-1}
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6             # d1
    movsd   %xmm6, %xmm7
    mulsd   %xmm6, %xmm7
    mulsd   .Lc1312(%rip), %xmm7
    movsd   %xmm1, %xmm5
    mulsd   .Lc4(%rip), %xmm5        # 4*q_{i-1}
    movsd   %xmm0, %xmm8
    subsd   %xmm5, %xmm8
    movsd   %xmm2, %xmm5
    mulsd   .Lc3(%rip), %xmm5        # 3*q_i
    addsd   %xmm5, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lc14(%rip), %xmm8
    addsd   %xmm8, %xmm7             # xmm7 = beta1

    # ---- beta2 = 13/12*(qm_ - 2q0 + qp_)^2 + 1/4*(qm_ - qp_)^2
    movsd   %xmm2, %xmm5
    mulsd   .Lc2(%rip), %xmm5        # 2*q_i
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6             # d2
    movsd   %xmm6, %xmm8
    mulsd   %xmm6, %xmm8
    mulsd   .Lc1312(%rip), %xmm8
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc14(%rip), %xmm5
    addsd   %xmm5, %xmm8             # xmm8 = beta2

    # ---- beta3 = 13/12*(q0 - 2qp_ + qpp)^2 + 1/4*(3q0 - 4qp_ + qpp)^2
    movsd   %xmm3, %xmm5
    mulsd   .Lc2(%rip), %xmm5        # 2*q_{i+1}
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6             # d3
    movsd   %xmm6, %xmm10
    mulsd   %xmm6, %xmm10
    mulsd   .Lc1312(%rip), %xmm10
    movsd   %xmm3, %xmm5
    mulsd   .Lc4(%rip), %xmm5        # 4*q_{i+1}
    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6        # 3*q_i
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc14(%rip), %xmm6
    addsd   %xmm6, %xmm10            # xmm10 = beta3

    # ---- tau5 = |beta1 - beta3|
    movsd   %xmm7, %xmm11
    subsd   %xmm10, %xmm11
    andpd   .Labsmask(%rip), %xmm11

    # ---- alpha+_k = g+_k * (1 + tau/(beta_k + eps))
    movsd   %xmm11, %xmm13
    movsd   %xmm7, %xmm9
    addsd   .Leps(%rip), %xmm9
    divsd   %xmm9, %xmm13
    addsd   .Lone(%rip), %xmm13
    mulsd   .Lg1(%rip), %xmm13
    movsd   %xmm13, %xmm5            # alpha+1
    movsd   %xmm11, %xmm13
    movsd   %xmm8, %xmm9
    addsd   .Leps(%rip), %xmm9
    divsd   %xmm9, %xmm13
    addsd   .Lone(%rip), %xmm13
    mulsd   .Lg2(%rip), %xmm13
    movsd   %xmm13, %xmm6            # alpha+2
    movsd   %xmm11, %xmm13
    movsd   %xmm10, %xmm9
    addsd   .Leps(%rip), %xmm9
    divsd   %xmm9, %xmm13
    addsd   .Lone(%rip), %xmm13
    mulsd   .Lg3(%rip), %xmm13
    movsd   %xmm13, %xmm12           # alpha+3

    # ---- alpha-_k = g-_k * (1 + tau/(beta_k + eps))
    movsd   %xmm11, %xmm13
    movsd   %xmm7, %xmm9
    addsd   .Leps(%rip), %xmm9
    divsd   %xmm9, %xmm13
    addsd   .Lone(%rip), %xmm13
    mulsd   .Lg3(%rip), %xmm13
    movsd   %xmm13, %xmm7            # alpha-1
    movsd   %xmm11, %xmm13
    movsd   %xmm8, %xmm9
    addsd   .Leps(%rip), %xmm9
    divsd   %xmm9, %xmm13
    addsd   .Lone(%rip), %xmm13
    mulsd   .Lg2(%rip), %xmm13
    movsd   %xmm13, %xmm8            # alpha-2
    movsd   %xmm11, %xmm13
    movsd   %xmm10, %xmm9
    addsd   .Leps(%rip), %xmm9
    divsd   %xmm9, %xmm13
    addsd   .Lone(%rip), %xmm13
    mulsd   .Lg1(%rip), %xmm13
    movsd   %xmm13, %xmm10           # alpha-3

    # ---- normalize: omega+_k = alpha+_k / sum_k alpha+_k
    movsd   %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    addsd   %xmm12, %xmm9
    divsd   %xmm9, %xmm5
    divsd   %xmm9, %xmm6
    divsd   %xmm9, %xmm12
    # ---- normalize: omega-_k
    movsd   %xmm7, %xmm9
    addsd   %xmm8, %xmm9
    addsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm7
    divsd   %xmm9, %xmm8
    divsd   %xmm9, %xmm10

    # ---- Psum = sum_k omega+_k * P_k (accumulator xmm11, tau is dead now)
    # P1 = (1/3)qmm - (7/6)qm_ + (11/6)q0
    movsd   %xmm0, %xmm13
    mulsd   .Lc13(%rip), %xmm13
    movsd   %xmm1, %xmm9
    mulsd   .Lc76(%rip), %xmm9
    subsd   %xmm9, %xmm13
    movsd   %xmm2, %xmm9
    mulsd   .Lc116(%rip), %xmm9
    addsd   %xmm9, %xmm13
    mulsd   %xmm5, %xmm13
    movsd   %xmm13, %xmm11
    # P2 = -(1/6)qm_ + (5/6)q0 + (1/3)qp_
    movsd   %xmm1, %xmm13
    mulsd   .Lc16(%rip), %xmm13
    movsd   %xmm2, %xmm9
    mulsd   .Lc56(%rip), %xmm9
    subsd   %xmm13, %xmm9
    movsd   %xmm3, %xmm13
    mulsd   .Lc13(%rip), %xmm13
    addsd   %xmm13, %xmm9
    mulsd   %xmm6, %xmm9
    addsd   %xmm9, %xmm11
    # P3 = (1/3)q0 + (5/6)qp_ - (1/6)qpp
    movsd   %xmm2, %xmm13
    mulsd   .Lc13(%rip), %xmm13
    movsd   %xmm3, %xmm9
    mulsd   .Lc56(%rip), %xmm9
    addsd   %xmm13, %xmm9
    movsd   %xmm4, %xmm13
    mulsd   .Lc16(%rip), %xmm13
    subsd   %xmm13, %xmm9
    mulsd   %xmm12, %xmm9
    addsd   %xmm9, %xmm11            # xmm11 = Psum

    # ---- Msum = sum_k omega-_k * M_k (accumulator xmm5, omega+_k dead now)
    # M1 = -(1/6)qmm + (5/6)qm_ + (1/3)q0
    movsd   %xmm0, %xmm13
    mulsd   .Lc16(%rip), %xmm13
    movsd   %xmm1, %xmm9
    mulsd   .Lc56(%rip), %xmm9
    subsd   %xmm13, %xmm9
    movsd   %xmm2, %xmm13
    mulsd   .Lc13(%rip), %xmm13
    addsd   %xmm13, %xmm9
    mulsd   %xmm7, %xmm9
    movsd   %xmm9, %xmm5
    # M2 = (1/3)qm_ + (5/6)q0 - (1/6)qp_
    movsd   %xmm1, %xmm13
    mulsd   .Lc13(%rip), %xmm13
    movsd   %xmm2, %xmm9
    mulsd   .Lc56(%rip), %xmm9
    addsd   %xmm13, %xmm9
    movsd   %xmm3, %xmm13
    mulsd   .Lc16(%rip), %xmm13
    subsd   %xmm13, %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm5
    # M3 = (11/6)q0 - (7/6)qp_ + (1/3)qpp
    movsd   %xmm2, %xmm13
    mulsd   .Lc116(%rip), %xmm13
    movsd   %xmm3, %xmm9
    mulsd   .Lc76(%rip), %xmm9
    subsd   %xmm9, %xmm13
    movsd   %xmm4, %xmm9
    mulsd   .Lc13(%rip), %xmm9
    addsd   %xmm9, %xmm13
    mulsd   %xmm10, %xmm13
    addsd   %xmm13, %xmm5            # xmm5 = Msum

    # ---- blend with flatness parameter f = flat[i]
    movsd   (%rdx), %xmm6            # f
    movsd   .Lone(%rip), %xmm9
    subsd   %xmm6, %xmm9             # 1 - f
    mulsd   %xmm6, %xmm11            # f*Psum
    mulsd   %xmm6, %xmm5             # f*Msum
    movsd   %xmm9, %xmm13
    mulsd   %xmm2, %xmm13            # (1-f)*q_i
    addsd   %xmm13, %xmm11           # u+
    addsd   %xmm13, %xmm5            # u-

    # ---- monotonicity: if (u+ - q_i)*(q_i - u-) <= 0, both = q_i
    movsd   %xmm11, %xmm13
    subsd   %xmm2, %xmm13            # u+ - q_i
    movsd   %xmm2, %xmm9
    subsd   %xmm5, %xmm9             # q_i - u-
    mulsd   %xmm9, %xmm13
    pxor    %xmm10, %xmm10
    comisd  %xmm10, %xmm13
    jbe     .Lreset
    movsd   %xmm5, (%rcx,%r10,8)     # qm[i][v] = u-
    movsd   %xmm11, (%r8,%r10,8)     # qp[i][v] = u+
    jmp     .Lnextv
.Lreset:
    movsd   %xmm2, (%rcx,%r10,8)
    movsd   %xmm2, (%r8,%r10,8)
.Lnextv:
    inc     %r10
    cmp     $7, %r10
    jl      .Lvar

    # ---- floor density (variable 0) and pressure (variable 4) in outputs
    movsd   (%rcx), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   (%r8), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%rcx), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%rcx)
    movsd   32(%r8), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r8)

    # ---- advance to next cell
    add     $56, %rsi
    add     $56, %rcx
    add     $56, %r8
    add     $8, %rdx
    dec     %r9
    jne     .Lcell
.Ldone:
    ret
    .size spark_weno, .-spark_weno
