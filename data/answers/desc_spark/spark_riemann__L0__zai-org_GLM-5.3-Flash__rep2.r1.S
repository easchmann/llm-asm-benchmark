/* call-id: 139911 */
/*
 * spark_riemann - hybrid HLL/HLLC approximate Riemann flux (SSE2 scalar, GNU as, AT&T)
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny, double *flux)
 *
 * Args: n=rdi, qm=rsi, qp=rdx, shock=rcx, hybrid=r8, tiny=xmm0, flux=r9
 */

    .text
    .globl spark_riemann
    .type  spark_riemann, @function

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    sub     $208, %rsp          # scratch: UL(0..39) UR(40..79) FL(80..119) FR(120..159) US(160..199)

    mov     %rdx, %r10          # r10 = L pointer  (qp + 7f)
    mov     %rsi, %r11          # r11 = R pointer  (qm + 7(f+1))
    add     $56, %r11
    lea     1(%rdi), %r12       # face counter = n + 1
    movsd   %xmm0, %xmm15       # xmm15 = tiny (kept for the whole loop)

.Lface:
    movsd   (%r10), %xmm0       # rL
    movsd   8(%r10), %xmm1      # uL
    movsd   32(%r10), %xmm2     # pL
    movsd   (%r11), %xmm3       # rR
    movsd   8(%r11), %xmm4      # uR
    movsd   32(%r11), %xmm5     # pR

    /* ---- positivity/tiny cutoff ---- */
    xorpd   %xmm7, %xmm7        # 0.0
    comisd  %xmm7, %xmm0
    jbe     .Ltc1
    comisd  %xmm15, %xmm0
    jb      .Lzero
.Ltc1:
    comisd  %xmm7, %xmm2
    jbe     .Ltc2
    comisd  %xmm15, %xmm2
    jb      .Lzero
.Ltc2:
    comisd  %xmm7, %xmm3
    jbe     .Ltc3
    comisd  %xmm15, %xmm3
    jb      .Lzero
.Ltc3:
    comisd  %xmm7, %xmm5
    jbe     .Ltc4
    comisd  %xmm15, %xmm5
    jb      .Lzero
.Ltc4:

    /* ---- sound speeds and wave speed bounds ---- */
    movsd   40(%r10), %xmm6     # gammaL
    mulsd   %xmm2, %xmm6
    divsd   %xmm0, %xmm6
    sqrtsd  %xmm6, %xmm6        # cL
    movsd   %xmm1, %xmm8
    subsd   %xmm6, %xmm8        # uL - cL
    movsd   %xmm1, %xmm9
    addsd   %xmm6, %xmm9        # uL + cL
    movsd   40(%r11), %xmm6     # gammaR
    mulsd   %xmm5, %xmm6
    divsd   %xmm3, %xmm6
    sqrtsd  %xmm6, %xmm6        # cR
    movsd   %xmm4, %xmm10
    subsd   %xmm6, %xmm10       # uR - cR
    minsd   %xmm10, %xmm8       # SL
    movsd   %xmm4, %xmm10
    addsd   %xmm6, %xmm10       # uR + cR
    maxsd   %xmm10, %xmm9       # SR

    movsd   .Lhalf(%rip), %xmm14    # 0.5

    /* ---- left conserved state and flux ---- */
    movsd   %xmm0, (%rsp)           # UL[0] = rL
    movsd   16(%r10), %xmm7         # vyL
    movsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6            # vx^2
    mulsd   %xmm7, %xmm7            # vy^2
    addsd   %xmm6, %xmm7            # vx^2+vy^2
    movsd   24(%r10), %xmm11        # vzL
    mulsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm7           # u2L
    movsd   48(%r10), %xmm12        # rhoE_L
    movsd   %xmm0, %xmm6
    mulsd   %xmm14, %xmm6           # 0.5*rL
    mulsd   %xmm7, %xmm6            # *u2L
    addsd   %xmm12, %xmm6           # UL[4]
    movsd   %xmm6, 32(%rsp)
    movsd   %xmm1, %xmm6
    mulsd   %xmm0, %xmm6            # rL*uL
    movsd   %xmm6, 8(%rsp)          # UL[1]
    movsd   %xmm6, 80(%rsp)         # FL[0]
    movsd   16(%r10), %xmm6
    mulsd   %xmm0, %xmm6            # rL*vyL
    movsd   %xmm6, 16(%rsp)         # UL[2]
    movsd   24(%r10), %xmm6         # vzL (reload: xmm11 holds vz^2)
    mulsd   %xmm0, %xmm6            # rL*vzL
    movsd   %xmm6, 24(%rsp)         # UL[3]
    movsd   %xmm1, %xmm6
    mulsd   %xmm0, %xmm6            # FL[0]
    mulsd   %xmm1, %xmm6            # *uL
    addsd   %xmm2, %xmm6            # +pL
    movsd   %xmm6, 88(%rsp)         # FL[1]
    movsd   80(%rsp), %xmm6
    mulsd   16(%r10), %xmm6         # FL[0]*vyL
    movsd   %xmm6, 96(%rsp)         # FL[2]
    movsd   80(%rsp), %xmm6
    mulsd   24(%r10), %xmm6         # FL[0]*vzL
    movsd   %xmm6, 104(%rsp)        # FL[3]
    movsd   32(%rsp), %xmm6         # UL[4]
    addsd   %xmm2, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 112(%rsp)        # FL[4]

    /* ---- right conserved state and flux ---- */
    movsd   %xmm3, 40(%rsp)         # UR[0] = rR
    movsd   16(%r11), %xmm7         # vyR
    movsd   %xmm4, %xmm6
    mulsd   %xmm4, %xmm6            # vx^2
    mulsd   %xmm7, %xmm7
    addsd   %xmm6, %xmm7
    movsd   24(%r11), %xmm10        # vzR
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm7           # u2R
    movsd   48(%r11), %xmm12        # rhoE_R
    movsd   %xmm3, %xmm6
    mulsd   %xmm14, %xmm6           # 0.5*rR
    mulsd   %xmm7, %xmm6
    addsd   %xmm12, %xmm6           # UR[4]
    movsd   %xmm6, 72(%rsp)
    movsd   %xmm4, %xmm6
    mulsd   %xmm3, %xmm6            # rR*uR
    movsd   %xmm6, 48(%rsp)         # UR[1]
    movsd   %xmm6, 120(%rsp)        # FR[0]
    movsd   16(%r11), %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, 56(%rsp)         # UR[2]
    movsd   24(%r11), %xmm6         # vzR (reload: xmm10 holds vz^2)
    mulsd   %xmm3, %xmm6            # rR*vzR
    movsd   %xmm6, 64(%rsp)         # UR[3]
    movsd   %xmm4, %xmm6
    mulsd   %xmm3, %xmm6            # FR[0]
    mulsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 128(%rsp)        # FR[1]
    movsd   120(%rsp), %xmm6
    mulsd   16(%r11), %xmm6
    movsd   %xmm6, 136(%rsp)        # FR[2]
    movsd   120(%rsp), %xmm6
    mulsd   24(%r11), %xmm6
    movsd   %xmm6, 144(%rsp)        # FR[3]
    movsd   72(%rsp), %xmm6
    addsd   %xmm5, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, 152(%rsp)        # FR[4]

    /* ---- hybrid flag / shock detection ---- */
    testq   %r8, %r8
    je      .Lnh
    mov     (%rcx), %rax            # shock[f]
    orq     8(%rcx), %rax           # shock[f+1]
    jne     .Lhyb

.Lnh:
    xorpd   %xmm7, %xmm7
    comisd  %xmm7, %xmm8            # SL >= 0 ?
    jae     .LcpFL

    /* ---- HLLC ---- */
    movsd   %xmm8, %xmm11
    subsd   %xmm1, %xmm11           # nL = SL - uL
    movsd   %xmm9, %xmm12
    subsd   %xmm4, %xmm12           # nR = SR - uR

    movsd   %xmm3, %xmm7
    mulsd   %xmm4, %xmm7            # rR*uR
    mulsd   %xmm12, %xmm7           # rR*uR*nR
    movsd   %xmm3, %xmm6
    mulsd   %xmm12, %xmm6           # rR*nR
    movsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14           # rL*uL
    mulsd   %xmm11, %xmm14          # rL*uL*nL
    movsd   %xmm0, %xmm13
    mulsd   %xmm11, %xmm13          # rL*nL
    subsd   %xmm13, %xmm6           # denom = rR*nR - rL*nL
    subsd   %xmm14, %xmm7           # - rL*uL*nL
    addsd   %xmm2, %xmm7            # + pL
    subsd   %xmm5, %xmm7            # - pR
    divsd   %xmm6, %xmm7            # qs

    movsd   %xmm8, %xmm13
    subsd   %xmm7, %xmm13           # dL = SL - qs
    movsd   %xmm9, %xmm14
    subsd   %xmm7, %xmm14           # dR = SR - qs

    movsd   %xmm0, %xmm6
    mulsd   %xmm11, %xmm6           # rL*nL
    movsd   %xmm7, %xmm10
    subsd   %xmm1, %xmm10           # qs - uL
    mulsd   %xmm10, %xmm6
    addsd   %xmm2, %xmm6            # ps

    xorpd   %xmm10, %xmm10
    comisd  %xmm10, %xmm7           # qs >= 0 ?
    jae     .LstarL
    comisd  %xmm10, %xmm9           # SR >= 0 ?
    jae     .LstarR
    jmp     .LcpFR

.LstarL:                            # left star region
    mulsd   %xmm7, %xmm6            # ps*qs
    movsd   %xmm2, %xmm10
    mulsd   %xmm1, %xmm10           # pL*uL
    subsd   %xmm10, %xmm6           # ps*qs - pL*uL
    divsd   %xmm13, %xmm6           # /dL
    movsd   (%rsp), %xmm9           # UL[0]
    mulsd   %xmm11, %xmm9
    divsd   %xmm13, %xmm9           # US[0]
    movsd   %xmm9, 160(%rsp)
    mulsd   %xmm7, %xmm9            # US[1] = US[0]*qs
    movsd   %xmm9, 168(%rsp)
    movsd   16(%rsp), %xmm9         # UL[2]
    mulsd   %xmm11, %xmm9
    divsd   %xmm13, %xmm9
    movsd   %xmm9, 176(%rsp)        # US[2]
    movsd   24(%rsp), %xmm9         # UL[3]
    mulsd   %xmm11, %xmm9
    divsd   %xmm13, %xmm9
    movsd   %xmm9, 184(%rsp)        # US[3]
    movsd   32(%rsp), %xmm9         # UL[4]
    mulsd   %xmm11, %xmm9
    divsd   %xmm13, %xmm9
    addsd   %xmm6, %xmm9
    movsd   %xmm9, 192(%rsp)        # US[4]
    xor     %esi, %esi
.LflL:
    movsd   160(%rsp,%rsi), %xmm9   # US[v]
    subsd   (%rsp,%rsi), %xmm9      # - UL[v]
    mulsd   %xmm8, %xmm9            # * SL
    addsd   80(%rsp,%rsi), %xmm9    # + FL[v]
    movsd   %xmm9, (%r9,%rsi)
    add     $8, %rsi
    cmp     $40, %rsi
    jne     .LflL
    jmp     .Lnext

.LstarR:                            # right star region
    mulsd   %xmm7, %xmm6            # ps*qs
    movsd   %xmm5, %xmm10
    mulsd   %xmm4, %xmm10           # pR*uR
    subsd   %xmm10, %xmm6           # ps*qs - pR*uR
    divsd   %xmm14, %xmm6           # /dR
    movsd   40(%rsp), %xmm0         # UR[0]
    mulsd   %xmm12, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 160(%rsp)        # US[0]
    mulsd   %xmm7, %xmm0            # US[1] = US[0]*qs
    movsd   %xmm0, 168(%rsp)
    movsd   56(%rsp), %xmm0         # UR[2]
    mulsd   %xmm12, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 176(%rsp)        # US[2]
    movsd   64(%rsp), %xmm0         # UR[3]
    mulsd   %xmm12, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 184(%rsp)        # US[3]
    movsd   72(%rsp), %xmm0         # UR[4]
    mulsd   %xmm12, %xmm0
    divsd   %xmm14, %xmm0
    addsd   %xmm6, %xmm0
    movsd   %xmm0, 192(%rsp)        # US[4]
    xor     %esi, %esi
.LflR:
    movsd   160(%rsp,%rsi), %xmm0   # US[v]
    subsd   40(%rsp,%rsi), %xmm0    # - UR[v]
    mulsd   %xmm9, %xmm0            # * SR
    addsd   120(%rsp,%rsi), %xmm0   # + FR[v]
    movsd   %xmm0, (%r9,%rsi)
    add     $8, %rsi
    cmp     $40, %rsi
    jne     .LflR
    jmp     .Lnext

.Lhyb:                              # hybrid (shock) branch
    xorpd   %xmm7, %xmm7
    comisd  %xmm7, %xmm8            # SL > 0 ?
    ja      .LcpFL
    comisd  %xmm7, %xmm9            # SR < 0 ?
    jb      .LcpFR
    movsd   %xmm9, %xmm10
    subsd   %xmm8, %xmm10           # SR - SL
    movsd   %xmm9, %xmm13
    mulsd   %xmm8, %xmm13           # SR*SL
    xor     %esi, %esi
.Lhll:
    movsd   80(%rsp,%rsi), %xmm6    # FL[v]
    mulsd   %xmm9, %xmm6            # * SR
    movsd   120(%rsp,%rsi), %xmm7   # FR[v]
    mulsd   %xmm8, %xmm7            # * SL
    subsd   %xmm7, %xmm6
    movsd   40(%rsp,%rsi), %xmm7    # UR[v]
    subsd   (%rsp,%rsi), %xmm7      # - UL[v]
    mulsd   %xmm13, %xmm7           # * SR*SL
    addsd   %xmm7, %xmm6
    divsd   %xmm10, %xmm6
    movsd   %xmm6, (%r9,%rsi)
    add     $8, %rsi
    cmp     $40, %rsi
    jne     .Lhll
    jmp     .Lnext

.LcpFL:
    xor     %esi, %esi
.LcpFL1:
    movsd   80(%rsp,%rsi), %xmm6
    movsd   %xmm6, (%r9,%rsi)
    add     $8, %rsi
    cmp     $40, %rsi
    jne     .LcpFL1
    jmp     .Lnext

.LcpFR:
    xor     %esi, %esi
.LcpFR1:
    movsd   120(%rsp,%rsi), %xmm6
    movsd   %xmm6, (%r9,%rsi)
    add     $8, %rsi
    cmp     $40, %rsi
    jne     .LcpFR1
    jmp     .Lnext

.Lzero:
    xorpd   %xmm6, %xmm6
    movupd  %xmm6, (%r9)
    movupd  %xmm6, 16(%r9)
    movsd   %xmm6, 32(%r9)
    jmp     .Lnext

.Lnext:
    add     $56, %r10
    add     $56, %r11
    add     $40, %r9
    add     $8, %rcx
    dec     %r12
    jne     .Lface

    add     $208, %rsp
    pop     %r12
    pop     %rbp
    ret

    .size spark_riemann, . - spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
