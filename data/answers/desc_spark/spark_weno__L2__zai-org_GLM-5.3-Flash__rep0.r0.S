# spark_weno: WENO-Z reconstruction, one cell at a time, all 7 variables.
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
# System V AMD64: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
#                 rcx=qm, r8=qp

    .section .rodata
    .align 16
.Labsmask:                      # to clear sign bit (|x|)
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
.Lc13:                          # 1/3
    .double 0.3333333333333333
.Lc16:                          # 1/6
    .double 0.16666666666666666
.Lc56:                          # 5/6
    .double 0.8333333333333334
.Lc76:                          # 7/6
    .double 1.1666666666666667
.Lc116:                         # 11/6
    .double 1.8333333333333333
.Lc1312:                        # 13/12
    .double 1.0833333333333333
.Lc14:                          # 1/4
    .double 0.25
.Lg1:                           # gamma^+_1 = gamma^-_3
    .double 0.1
.Lg2:                           # gamma^+_2 = gamma^-_2
    .double 0.6
.Lg3:                           # gamma^+_3 = gamma^-_1
    .double 0.3

    .text
    .globl spark_weno
    .type  spark_weno, @function
    .p2align 4
spark_weno:
    movsd   xmm14, xmm0             # xmm14 = smalldens
    movsd   xmm15, xmm1             # xmm15 = smallpres
    mov     r9, rdi                 # cell counter
    test    r9, r9
    je      .Ldone

    # Per cell: rsi -> q[7*(i-2)] (i.e. q_{i-2}), rdx -> flat[i],
    #           rcx -> qm[7*i], r8 -> qp[7*i]
.Lcell:
    xor     r10d, r10d              # variable index v = 0..6
.Lvar:
    # load q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} for variable v
    movsd   xmm0, [rsi + r10*8]
    movsd   xmm1, [rsi + r10*8 + 56]
    movsd   xmm2, [rsi + r10*8 + 112]
    movsd   xmm3, [rsi + r10*8 + 168]
    movsd   xmm4, [rsi + r10*8 + 224]

    # ---- beta1 = 13/12*(qmm - 2qm_ + q0)^2 + 1/4*(qmm - 4qm_ + 3q0)^2
    movsd   xmm5, xmm1
    mulsd   xmm5, [rip + .Lc2]      # 2*qm_
    movsd   xmm6, xmm0
    subsd   xmm6, xmm5
    addsd   xmm6, xmm2              # d1 = qmm - 2qm_ + q0
    movsd   xmm7, xmm6
    mulsd   xmm7, xmm6
    mulsd   xmm7, [rip + .Lc1312]
    movsd   xmm5, xmm1
    mulsd   xmm5, [rip + .Lc4]      # 4*qm_
    movsd   xmm8, xmm0
    subsd   xmm8, xmm5
    movsd   xmm5, xmm2
    mulsd   xmm5, [rip + .Lc3]      # 3*q0
    addsd   xmm8, xmm5
    mulsd   xmm8, xmm8
    mulsd   xmm8, [rip + .Lc14]
    addsd   xmm7, xmm8              # xmm7 = beta1

    # ---- beta2 = 13/12*(qm_ - 2q0 + qp_)^2 + 1/4*(qm_ - qp_)^2
    movsd   xmm5, xmm2
    mulsd   xmm5, [rip + .Lc2]      # 2*q0
    movsd   xmm6, xmm1
    subsd   xmm6, xmm5
    addsd   xmm6, xmm3              # d2
    movsd   xmm8, xmm6
    mulsd   xmm8, xmm6
    mulsd   xmm8, [rip + .Lc1312]
    movsd   xmm5, xmm1
    subsd   xmm5, xmm3
    mulsd   xmm5, xmm5
    mulsd   xmm5, [rip + .Lc14]
    addsd   xmm8, xmm5              # xmm8 = beta2

    # ---- beta3 = 13/12*(q0 - 2qp_ + qpp)^2 + 1/4*(3q0 - 4qp_ + qpp)^2
    movsd   xmm5, xmm3
    mulsd   xmm5, [rip + .Lc2]      # 2*qp_
    movsd   xmm6, xmm2
    subsd   xmm6, xmm5
    addsd   xmm6, xmm4              # d3
    movsd   xmm10, xmm6
    mulsd   xmm10, xmm6
    mulsd   xmm10, [rip + .Lc1312]
    movsd   xmm5, xmm3
    mulsd   xmm5, [rip + .Lc4]      # 4*qp_
    movsd   xmm6, xmm2
    mulsd   xmm6, [rip + .Lc3]      # 3*q0
    subsd   xmm6, xmm5
    addsd   xmm6, xmm4
    mulsd   xmm6, xmm6
    mulsd   xmm6, [rip + .Lc14]
    addsd   xmm10, xmm6             # xmm10 = beta3

    # ---- tau5 = |beta1 - beta3|
    movsd   xmm11, xmm7
    subsd   xmm11, xmm10
    andpd   xmm11, [rip + .Labsmask]

    # ---- alpha^+_k = g^+_k * (1 + tau/(beta_k + eps))
    # alpha+1 (gamma 0.1) -> xmm5
    movsd   xmm13, xmm11
    movsd   xmm9, xmm7
    addsd   xmm9, [rip + .Leps]
    divsd   xmm13, xmm9
    addsd   xmm13, [rip + .Lone]
    mulsd   xmm13, [rip + .Lg1]
    movsd   xmm5, xmm13
    # alpha+2 (gamma 0.6) -> xmm6
    movsd   xmm13, xmm11
    movsd   xmm9, xmm8
    addsd   xmm9, [rip + .Leps]
    divsd   xmm13, xmm9
    addsd   xmm13, [rip + .Lone]
    mulsd   xmm13, [rip + .Lg2]
    movsd   xmm6, xmm13
    # alpha+3 (gamma 0.3) -> xmm12
    movsd   xmm13, xmm11
    movsd   xmm9, xmm10
    addsd   xmm9, [rip + .Leps]
    divsd   xmm13, xmm9
    addsd   xmm13, [rip + .Lone]
    mulsd   xmm13, [rip + .Lg3]
    movsd   xmm12, xmm13
    # ---- alpha^-_k = g^-_k * (1 + tau/(beta_k + eps))
    # alpha-1 (gamma 0.3) -> xmm7 (beta1 no longer needed)
    movsd   xmm13, xmm11
    movsd   xmm9, xmm7
    addsd   xmm9, [rip + .Leps]
    divsd   xmm13, xmm9
    addsd   xmm13, [rip + .Lone]
    mulsd   xmm13, [rip + .Lg3]
    movsd   xmm7, xmm13
    # alpha-2 (gamma 0.6) -> xmm8
    movsd   xmm13, xmm11
    movsd   xmm9, xmm8
    addsd   xmm9, [rip + .Leps]
    divsd   xmm13, xmm9
    addsd   xmm13, [rip + .Lone]
    mulsd   xmm13, [rip + .Lg2]
    movsd   xmm8, xmm13
    # alpha-3 (gamma 0.1) -> xmm10
    movsd   xmm13, xmm11
    movsd   xmm9, xmm10
    addsd   xmm9, [rip + .Leps]
    divsd   xmm13, xmm9
    addsd   xmm13, [rip + .Lone]
    mulsd   xmm13, [rip + .Lg1]
    movsd   xmm10, xmm13

    # ---- normalize: omega^+_k = alpha^+_k / sum
    movsd   xmm9, xmm5
    addsd   xmm9, xmm6
    addsd   xmm9, xmm12
    divsd   xmm5, xmm9
    divsd   xmm6, xmm9
    divsd   xmm12, xmm9
    # omega^-_k
    movsd   xmm9, xmm7
    addsd   xmm9, xmm8
    addsd   xmm9, xmm10
    divsd   xmm7, xmm9
    divsd   xmm8, xmm9
    divsd   xmm10, xmm9

    # tau (xmm11) is dead from here on; reuse as Psum accumulator
    # ---- Psum = sum_k omega^+_k * P_k
    # P1 = (1/3)qmm - (7/6)qm_ + (11/6)q0
    movsd   xmm13, xmm0
    mulsd   xmm13, [rip + .Lc13]
    movsd   xmm9, xmm1
    mulsd   xmm9, [rip + .Lc76]
    subsd   xmm13, xmm9
    movsd   xmm9, xmm2
    mulsd   xmm9, [rip + .Lc116]
    addsd   xmm13, xmm9
    mulsd   xmm13, xmm5             # omega+_1 * P1
    movsd   xmm11, xmm13
    # P2 = -(1/6)qm_ + (5/6)q0 + (1/3)qp_
    movsd   xmm13, xmm1
    mulsd   xmm13, [rip + .Lc16]
    movsd   xmm9, xmm2
    mulsd   xmm9, [rip + .Lc56]
    subsd   xmm9, xmm13
    movsd   xmm13, xmm3
    mulsd   xmm13, [rip + .Lc13]
    addsd   xmm9, xmm13
    mulsd   xmm9, xmm6              # omega+_2 * P2
    addsd   xmm11, xmm9
    # P3 = (1/3)q0 + (5/6)qp_ - (1/6)qpp
    movsd   xmm13, xmm2
    mulsd   xmm13, [rip + .Lc13]
    movsd   xmm9, xmm3
    mulsd   xmm9, [rip + .Lc56]
    addsd   xmm9, xmm13
    movsd   xmm13, xmm4
    mulsd   xmm13, [rip + .Lc16]
    subsd   xmm9, xmm13
    mulsd   xmm9, xmm12             # omega+_3 * P3
    addsd   xmm11, xmm9             # xmm11 = Psum

    # ---- Msum = sum_k omega^-_k * M_k  (reuse xmm5 as accumulator)
    # M1 = -(1/6)qmm + (5/6)qm_ + (1/3)q0
    movsd   xmm13, xmm0
    mulsd   xmm13, [rip + .Lc16]
    movsd   xmm9, xmm1
    mulsd   xmm9, [rip + .Lc56]
    subsd   xmm9, xmm13
    movsd   xmm13, xmm2
    mulsd   xmm13, [rip + .Lc13]
    addsd   xmm9, xmm13
    mulsd   xmm9, xmm7              # omega-_1 * M1
    movsd   xmm5, xmm9
    # M2 = (1/3)qm_ + (5/6)q0 - (1/6)qp_
    movsd   xmm13, xmm1
    mulsd   xmm13, [rip + .Lc13]
    movsd   xmm9, xmm2
    mulsd   xmm9, [rip + .Lc56]
    addsd   xmm9, xmm13
    movsd   xmm13, xmm3
    mulsd   xmm13, [rip + .Lc16]
    subsd   xmm9, xmm13
    mulsd   xmm9, xmm8              # omega-_2 * M2
    addsd   xmm5, xmm9
    # M3 = (11/6)q0 - (7/6)qp_ + (1/3)qpp
    movsd   xmm13, xmm2
    mulsd   xmm13, [rip + .Lc116]
    movsd   xmm9, xmm3
    mulsd   xmm9, [rip + .Lc76]
    subsd   xmm9, xmm13
    movsd   xmm13, xmm4
    mulsd   xmm13, [rip + .Lc13]
    addsd   xmm9, xmm13
    mulsd   xmm9, xmm10             # omega-_3 * M3
    addsd   xmm5, xmm9              # xmm5 = Msum

    # ---- blend with flatness: f = flat[i]
    movsd   xmm6, [rdx]             # f
    movsd   xmm9, [rip + .Lone]
    subsd   xmm9, xmm6              # 1 - f
    mulsd   xmm11, xmm6             # f*Psum
    mulsd   xmm5, xmm6              # f*Msum
    movsd   xmm13, xmm9
    mulsd   xmm13, xmm2             # (1-f)*q_i
    addsd   xmm11, xmm13            # u+ = f*Psum + (1-f)*q_i
    addsd   xmm5, xmm13             # u- = f*Msum + (1-f)*q_i

    # ---- monotonicity: if (u+ - q_i)*(q_i - u-) <= 0 -> both = q_i
    movsd   xmm13, xmm11
    subsd   xmm13, xmm2             # u+ - q_i
    movsd   xmm9, xmm2
    subsd   xmm9, xmm5              # q_i - u-
    mulsd   xmm13, xmm9
    pxor    xmm10, xmm10
    comisd  xmm13, xmm10
    jbe     .Lreset
    movsd   [rcx + r10*8], xmm5     # qm[i][v] = u-
    movsd   [r8  + r10*8], xmm11    # qp[i][v] = u+
    jmp     .Lnextv
.Lreset:
    movsd   [rcx + r10*8], xmm2
    movsd   [r8  + r10*8], xmm2
.Lnextv:
    inc     r10
    cmp     r10, 7
    jl      .Lvar

    # ---- floor density and pressure in qm[i] and qp[i]
    movsd   xmm0, [rcx]
    maxsd   xmm0, xmm14
    movsd   [rcx], xmm0
    movsd   xmm0, [r8]
    maxsd   xmm0, xmm14
    movsd   [r8], xmm0
    movsd   xmm0, [rcx + 32]        # pressure is variable index 4
    maxsd   xmm0, xmm15
    movsd   [rcx + 32], xmm0
    movsd   xmm0, [r8 + 32]
    maxsd   xmm0, xmm15
    movsd   [r8 + 32], xmm0

    # ---- advance to next cell
    add     rsi, 56
    add     rcx, 56
    add     r8, 56
    add     rdx, 8
    dec     r9
    jnz     .Lcell
.Ldone:
    ret
    .size spark_weno, .-spark_weno
