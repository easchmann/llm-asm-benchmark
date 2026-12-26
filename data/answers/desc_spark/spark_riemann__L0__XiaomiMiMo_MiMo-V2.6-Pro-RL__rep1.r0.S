    .text
    .globl  spark_riemann
    .type   spark_riemann, @function
    .align  16

spark_riemann:                          # rdi=n rsi=qm rdx=qp rcx=shock r8=hybrid xmm0=tiny r9=flux
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $248, %rsp                  # local arrays, 16-byte aligned stack
    movq    %rdx, %r12                  # r12 = L = qp + 7*(f)
    leaq    56(%rsi), %r13              # r13 = R = qm + 7*(f+1)
    movq    %rcx, %r15                  # r15 = &shock[f]
    movq    %r9,  %r14                  # r14 = &flux[5*f]
    leaq    1(%rdi), %rbx               # rbx = n+1 faces
    movsd   %xmm0, %xmm15               # xmm15 = tiny
    pxor    %xmm14, %xmm14              # xmm14 = 0.0

.Lloop:                                 # ---- tiny checks ----
    movsd   0(%r12), %xmm0
    ucomisd %xmm15, %xmm0
    jae     .Lc1
    ucomisd %xmm14, %xmm0
    ja      .Lzero_flux
.Lc1:
    movsd   32(%r12), %xmm0
    ucomisd %xmm15, %xmm0
    jae     .Lc2
    ucomisd %xmm14, %xmm0
    ja      .Lzero_flux
.Lc2:
    movsd   0(%r13), %xmm0
    ucomisd %xmm15, %xmm0
    jae     .Lc3
    ucomisd %xmm14, %xmm0
    ja      .Lzero_flux
.Lc3:
    movsd   32(%r13), %xmm0
    ucomisd %xmm15, %xmm0
    jae     .Lc4
    ucomisd %xmm14, %xmm0
    ja      .Lzero_flux
.Lc4:
    movsd   40(%r12), %xmm0             # cL = sqrt(gL*pL/rL)
    mulsd   32(%r12), %xmm0
    divsd   0(%r12), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   40(%r13), %xmm1             # cR = sqrt(gR*pR/rR)
    mulsd   32(%r13), %xmm1
    divsd   0(%r13), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   8(%r12), %xmm2              # uL
    movapd  %xmm2, %xmm3
    subsd   %xmm0, %xmm2                # uL-cL
    addsd   %xmm0, %xmm3                # uL+cL
    movsd   8(%r13), %xmm4              # uR
    movapd  %xmm4, %xmm5
    subsd   %xmm1, %xmm4                # uR-cR
    addsd   %xmm1, %xmm5                # uR+cR
    minsd   %xmm4, %xmm2                # SL
    maxsd   %xmm5, %xmm3                # SR
    movsd   %xmm2, -208(%rbp)           # SL
    movsd   %xmm3, -216(%rbp)           # SR

                                        # ---- UL ----
    movsd   0(%r12), %xmm4              # rL
    movsd   %xmm4, -40(%rbp)            # UL[0]
    unpcklpd %xmm4, %xmm4               # (rL,rL)
    movupd  8(%r12), %xmm5              # (uL,vL)
    movapd  %xmm5, %xmm6
    mulpd   %xmm4, %xmm5                # (rL*uL, rL*vL)
    movupd  %xmm5, -32(%rbp)            # UL[1], UL[2]
    movsd   24(%r12), %xmm7             # wL
    mulsd   %xmm4, %xmm7
    movsd   %xmm7, -16(%rbp)            # UL[3]
    mulpd   %xmm6, %xmm6                # (uL^2, vL^2)
    movapd  %xmm6, %xmm8
    unpckhpd %xmm6, %xmm8
    addsd   %xmm6, %xmm8                # uL^2+vL^2
    movsd   24(%r12), %xmm9
    mulsd   %xmm9, %xmm9                # wL^2
    addsd   %xmm9, %xmm8                # u2L
    mulsd   %xmm4, %xmm8                # rL*u2L
    mulsd   .LC0(%rip), %xmm8           # * 0.5
    addsd   48(%r12), %xmm8             # + rhoE_L
    movsd   %xmm8, -8(%rbp)             # UL[4]

                                        # ---- UR ----
    movsd   0(%r13), %xmm10             # rR
    movsd   %xmm10, -80(%rbp)           # UR[0]
    unpcklpd %xmm10, %xmm10
    movupd  8(%r13), %xmm11             # (uR,vR)
    movapd  %xmm11, %xmm12
    mulpd   %xmm10, %xmm11
    movupd  %xmm11, -72(%rbp)           # UR[1], UR[2]
    movsd   24(%r13), %xmm13            # wR
    mulsd   %xmm10, %xmm13
    movsd   %xmm13, -64(%rbp)           # UR[3]
    mulpd   %xmm12, %xmm12              # (uR^2, vR^2)
    movapd  %xmm12, %xmm13
    unpckhpd %xmm12, %xmm13
    addsd   %xmm12, %xmm13
    movsd   24(%r13), %xmm0
    mulsd   %xmm0, %xmm0                # wR^2
    addsd   %xmm0, %xmm13               # u2R
    mulsd   %xmm10, %xmm13              # rR*u2R
    mulsd   .LC0(%rip), %xmm13
    addsd   48(%r13), %xmm13
    movsd   %xmm13, -48(%rbp)           # UR[4]

                                        # ---- FL (uses rL*uL = UL[1]) ----
    movsd   -32(%rbp), %xmm0
    movsd   %xmm0, -120(%rbp)           # FL[0]
    movapd  %xmm0, %xmm1
    mulsd   8(%r12), %xmm1
    addsd   32(%r12), %xmm1
    movsd   %xmm1, -112(%rbp)           # FL[1]
    movapd  %xmm0, %xmm2
    mulsd   16(%r12), %xmm2
    movsd   %xmm2, -104(%rbp)           # FL[2]
    movapd  %xmm0, %xmm3
    mulsd   24(%r12), %xmm3
    movsd   %xmm3, -96(%rbp)            # FL[3]
    movsd   -8(%rbp), %xmm4             # UL[4]
    addsd   32(%r12), %xmm4
    mulsd   8(%r12), %xmm4
    movsd   %xmm4, -88(%rbp)            # FL[4]

                                        # ---- FR (uses rR*uR = UR[1]) ----
    movsd   -72(%rbp), %xmm0
    movsd   %xmm0, -160(%rbp)           # FR[0]
    movapd  %xmm0, %xmm1
    mulsd   8(%r13), %xmm1
    addsd   32(%r13), %xmm1
    movsd   %xmm1, -152(%rbp)           # FR[1]
    movapd  %xmm0, %xmm2
    mulsd   16(%r13), %xmm2
    movsd   %xmm2, -144(%rbp)           # FR[2]
    movapd  %xmm0, %xmm3
    mulsd   24(%r13), %xmm3
    movsd   %xmm3, -136(%rbp)           # FR[3]
    movsd   -48(%rbp), %xmm4            # UR[4]
    addsd   32(%r13), %xmm4
    mulsd   8(%r13), %xmm4
    movsd   %xmm4, -128(%rbp)           # FR[4]

                                        # ---- hybrid / normal dispatch ----
    testq   %r8, %r8
    jz      .Lnohyb
    movq    (%r15), %rax
    orq     8(%r15), %rax
    jnz     .Lhybrid
.Lnohyb:
    movsd   -208(%rbp), %xmm0           # SL
    ucomisd %xmm14, %xmm0
    jae     .LsetFL                     # SL >= 0 -> FL

                                        # ---- qs, nL, dL, ps ----
    movsd   0(%r13), %xmm0              # rR*uR*(SR-uR)
    mulsd   8(%r13), %xmm0
    movsd   -216(%rbp), %xmm1
    subsd   8(%r13), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   0(%r12), %xmm2              # rL*uL*(SL-uL)
    mulsd   8(%r12), %xmm2
    movsd   -208(%rbp), %xmm3
    subsd   8(%r12), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm0
    addsd   32(%r12), %xmm0
    subsd   32(%r13), %xmm0             # numerator
    movsd   0(%r13), %xmm4              # rR*(SR-uR)
    mulsd   %xmm1, %xmm4
    movsd   0(%r12), %xmm5              # rL*(SL-uL)
    mulsd   %xmm3, %xmm5
    subsd   %xmm5, %xmm4                # denominator
    divsd   %xmm4, %xmm0                # qs
    movsd   %xmm0, -224(%rbp)           # qs
    movsd   -208(%rbp), %xmm6           # SL
    movapd  %xmm6, %xmm7
    subsd   8(%r12), %xmm6              # nL = SL-uL
    subsd   %xmm0, %xmm7                # dL = SL-qs
    movapd  %xmm6, %xmm8
    mulsd   0(%r12), %xmm8              # rL*nL
    movapd  %xmm0, %xmm9
    subsd   8(%r12), %xmm9              # qs-uL
    mulsd   %xmm9, %xmm8
    addsd   32(%r12), %xmm8             # ps
    movsd   %xmm8, -232(%rbp)           # ps
    ucomisd %xmm14, %xmm0              # qs vs 0
    jae     .Lstar_left
    movsd   -216(%rbp), %xmm1           # SR
    ucomisd %xmm14, %xmm1
    jae     .Lstar_right
    jmp     .LsetFR

.Lstar_left:                            # star from L state
    movq    %r12, %r10
    leaq    -120(%rbp), %r11            # FF = FL, U = r11+80 = UL
    movsd   -208(%rbp), %xmm10          # S = SL
    movapd  %xmm10, %xmm11
    movsd   %xmm10, -240(%rbp)
    subsd   8(%r12), %xmm10            # n = SL-uL
    subsd   -224(%rbp), %xmm11         # d = SL-qs
    jmp     .Lstar_common

.Lstar_right:                           # star from R state
    movq    %r13, %r10
    leaq    -160(%rbp), %r11            # FF = FR, U = r11+80 = UR
    movsd   -216(%rbp), %xmm10          # S = SR
    movapd  %xmm10, %xmm11
    movsd   %xmm10, -240(%rbp)
    subsd   8(%r13), %xmm10            # n = SR-uR
    subsd   -224(%rbp), %xmm11         # d = SR-qs

.Lstar_common:                          # US[0..4] via U (r11+80), n (xmm10), d (xmm11)
    movsd   80(%r11), %xmm0             # U[0]
    mulsd   %xmm10, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, -200(%rbp)           # US[0]
    mulsd   -224(%rbp), %xmm0           # * qs
    movsd   %xmm0, -192(%rbp)           # US[1]
    movsd   96(%r11), %xmm1             # U[2]
    mulsd   %xmm10, %xmm1
    divsd   %xmm11, %xmm1
    movsd   %xmm1, -184(%rbp)           # US[2]
    movsd   104(%r11), %xmm1            # U[3]
    mulsd   %xmm10, %xmm1
    divsd   %xmm11, %xmm1
    movsd   %xmm1, -176(%rbp)           # US[3]
    movsd   112(%r11), %xmm1            # U[4]
    mulsd   %xmm10, %xmm1
    divsd   %xmm11, %xmm1               # U[4]*n/d
    movsd   -232(%rbp), %xmm2           # ps
    mulsd   -224(%rbp), %xmm2           # ps*qs
    movsd   32(%r10), %xmm3             # p
    mulsd   8(%r10), %xmm3              # p*u
    subsd   %xmm3, %xmm2
    divsd   %xmm11, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -168(%rbp)           # US[4]

                                        # ---- F = FF + S*(US-U) ----
.Lcompose:
    movsd   -240(%rbp), %xmm8           # S
    unpcklpd %xmm8, %xmm8               # (S,S)
    movupd  0(%r11), %xmm0              # FF[0..1]
    movupd  80(%r11), %xmm1             # U[0..1]
    movupd  -200(%rbp), %xmm2           # US[0..1]
    subpd   %xmm1, %xmm2
    mulpd   %xmm8, %xmm2
    addpd   %xmm2, %xmm0
    movupd  %xmm0, 0(%r14)
    movupd  16(%r11), %xmm0             # FF[2..3]
    movupd  96(%r11), %xmm1             # U[2..3]
    movupd  -184(%rbp), %xmm2           # US[2..3]
    subpd   %xmm1, %xmm2
    mulpd   %xmm8, %xmm2
    addpd   %xmm2, %xmm0
    movupd  %xmm0, 16(%r14)
    movsd   32(%r11), %xmm0             # FF[4]
    movsd   112(%r11), %xmm1            # U[4]
    movsd   -168(%rbp), %xmm2           # US[4]
    subsd   %xmm1, %xmm2
    mulsd   %xmm8, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext

                                        # ---- hybrid merges ----
.Lhybrid:
    movsd   -208(%rbp), %xmm0           # SL
    ucomisd %xmm14, %xmm0
    ja      .LsetFL                     # SL > 0
    movsd   -216(%rbp), %xmm0           # SR
    ucomisd %xmm14, %xmm0
    jp      .Lhyb_hll                   # unordered -> HLL
    jb      .LsetFR                     # SR < 0
.Lhyb_hll:
    movsd   -216(%rbp), %xmm12          # SR
    movsd   -208(%rbp), %xmm13          # SL
    movapd  %xmm12, %xmm8
    subsd   %xmm13, %xmm8               # SR-SL
    unpcklpd %xmm8, %xmm8               # (den,den)
    movapd  %xmm12, %xmm9
    mulsd   %xmm13, %xmm9               # SR*SL
    unpcklpd %xmm9, %xmm9
    unpcklpd %xmm12, %xmm12             # (SR,SR)
    unpcklpd %xmm13, %xmm13             # (SL,SL)
    movupd  -120(%rbp), %xmm0           # FL[0..1]
    movupd  -160(%rbp), %xmm1           # FR[0..1]
    movupd  -80(%rbp), %xmm2            # UR[0..1]
    movupd  -40(%rbp), %xmm3            # UL[0..1]
    mulpd   %xmm12, %xmm0
    mulpd   %xmm13, %xmm1
    subpd   %xmm1, %xmm0
    subpd   %xmm3, %xmm2
    mulpd   %xmm9, %xmm2
    addpd   %xmm2, %xmm0
    divpd   %xmm8, %xmm0
    movupd  %xmm0, 0(%r14)
    movupd  -104(%rbp), %xmm0           # FL[2..3]
    movupd  -144(%rbp), %xmm1           # FR[2..3]
    movupd  -64(%rbp), %xmm2            # UR[2..3]
    movupd  -24(%rbp), %xmm3            # UL[2..3]
    mulpd   %xmm12, %xmm0
    mulpd   %xmm13, %xmm1
    subpd   %xmm1, %xmm0
    subpd   %xmm3, %xmm2
    mulpd   %xmm9, %xmm2
    addpd   %xmm2, %xmm0
    divpd   %xmm8, %xmm0
    movupd  %xmm0, 16(%r14)
    movsd   -88(%rbp), %xmm0            # FL[4]
    movsd   -128(%rbp), %xmm1           # FR[4]
    movsd   -48(%rbp), %xmm2            # UR[4]
    movsd   -8(%rbp), %xmm3             # UL[4]
    mulsd   %xmm12, %xmm0
    mulsd   %xmm13, %xmm1
    subsd   %xmm1, %xmm0
    subsd   %xmm3, %xmm2
    mulsd   %xmm9, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm8, %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext

                                        # ---- simple copies ----
.LsetFL:
    movupd  -120(%rbp), %xmm0
    movupd  %xmm0, 0(%r14)
    movupd  -104(%rbp), %xmm0
    movupd  %xmm0, 16(%r14)
    movsd   -88(%rbp), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext

.LsetFR:
    movupd  -160(%rbp), %xmm0
    movupd  %xmm0, 0(%r14)
    movupd  -144(%rbp), %xmm0
    movupd  %xmm0, 16(%r14)
    movsd   -128(%rbp), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext

.Lzero_flux:
    movupd  %xmm14, 0(%r14)
    movupd  %xmm14, 16(%r14)
    movsd   %xmm14, 32(%r14)

.Lnext:
    addq    $56, %r12
    addq    $56, %r13
    addq    $40, %r14
    addq    $8,  %r15
    decq    %rbx
    jnz     .Lloop

    addq    $248, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spark_riemann, .-spark_riemann

    .section .rodata
    .align  8
.LC0:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
