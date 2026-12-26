# void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#                     long hybrid, double tiny, double *flux)
#
# enum { DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 }
#
# AT&T syntax, x86-64 SysV calling convention.
# Integer args: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, r9=flux
# FP args:      xmm0=tiny

    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $600, %rsp
    and     $-32, %rsp

    # Persistent slots:
    #  0  : tiny
    #  8  : n
    # 16  : qm
    # 24  : qp
    # 32  : shock
    # 40  : hybrid
    # 48  : flux
    # 56  : f
    # 64  : F ptr
    # 72  : shock_f
    # 80  : shock_f1
    # 88..136 (7 doubles): L fields rL,uL,vL,wL,pL,gL,eL  (step 8)
    # 144..192(7 doubles): R fields
    # 200: cL  208: cR  216: SL  224: SR
    # 232: UL[0..4] (40 bytes) -> 232,240,248,256,264
    # 272: UR[0..4] -> 272,280,288,296,304
    # 312: FL[0..4] -> 312,320,328,336,344
    # 352: FR[0..4] -> 352,360,368,376,384
    # 392: qs  400: nL  408: dL  416: nR  424: dR  432: ps
    # 440: US[0..4] -> 440,448,456,464,472
    # 480: S   488: scratch

    mov     %rdi, 8(%rsp)
    mov     %rsi, 16(%rsp)
    mov     %rdx, 24(%rsp)
    mov     %rcx, 32(%rsp)
    mov     %r8,  40(%rsp)
    mov     %r9,  48(%rsp)
    movsd   %xmm0, 0(%rsp)

    xor     %r10, %r10

.Lloop:
    mov     8(%rsp), %rax
    cmp     %rax, %r10
    jg      .Ldone
    mov     %r10, 56(%rsp)

    mov     24(%rsp), %r14    # qp
    mov     16(%rsp), %r13    # qm
    mov     48(%rsp), %rbp    # flux
    mov     32(%rsp), %r15    # shock

    mov     %r10, %rax
    imul    $56, %rax, %rax
    lea     (%r14, %rax), %r8   # L

    lea     1(%r10), %rax
    imul    $56, %rax, %rax
    lea     (%r13, %rax), %r9   # R

    mov     %r10, %rax
    imul    $40, %rax, %rax
    lea     (%rbp, %rax), %rcx  # F
    mov     %rcx, 64(%rsp)

    mov     (%r15, %r10, 8), %rax
    mov     %rax, 72(%rsp)
    mov     8(%r15, %r10, 8), %rax
    mov     %rax, 80(%rsp)

    movsd   0(%r8), %xmm0
    movsd   %xmm0, 88(%rsp)
    movsd   8(%r8), %xmm0
    movsd   %xmm0, 96(%rsp)
    movsd   16(%r8), %xmm0
    movsd   %xmm0, 104(%rsp)
    movsd   24(%r8), %xmm0
    movsd   %xmm0, 112(%rsp)
    movsd   32(%r8), %xmm0
    movsd   %xmm0, 120(%rsp)
    movsd   40(%r8), %xmm0
    movsd   %xmm0, 128(%rsp)
    movsd   48(%r8), %xmm0
    movsd   %xmm0, 136(%rsp)

    movsd   0(%r9), %xmm0
    movsd   %xmm0, 144(%rsp)
    movsd   8(%r9), %xmm0
    movsd   %xmm0, 152(%rsp)
    movsd   16(%r9), %xmm0
    movsd   %xmm0, 160(%rsp)
    movsd   24(%r9), %xmm0
    movsd   %xmm0, 168(%rsp)
    movsd   32(%r9), %xmm0
    movsd   %xmm0, 176(%rsp)
    movsd   40(%r9), %xmm0
    movsd   %xmm0, 184(%rsp)
    movsd   48(%r9), %xmm0
    movsd   %xmm0, 192(%rsp)

    movsd   0(%rsp), %xmm15
    xor     %r11d, %r11d

    movsd   88(%rsp), %xmm1
    pxor    %xmm0, %xmm0
    comisd  %xmm1, %xmm0
    jae     .LnoRL
    comisd  %xmm15, %xmm1
    jae     .LnoRL
    mov     $1, %r11d
.LnoRL:
    movsd   144(%rsp), %xmm1
    pxor    %xmm0, %xmm0
    comisd  %xmm1, %xmm0
    jae     .LnoRR
    comisd  %xmm15, %xmm1
    jae     .LnoRR
    mov     $1, %r11d
.LnoRR:
    movsd   120(%rsp), %xmm1
    pxor    %xmm0, %xmm0
    comisd  %xmm1, %xmm0
    jae     .LnoPL
    comisd  %xmm15, %xmm1
    jae     .LnoPL
    mov     $1, %r11d
.LnoPL:
    movsd   176(%rsp), %xmm1
    pxor    %xmm0, %xmm0
    comisd  %xmm1, %xmm0
    jae     .LnoPR
    comisd  %xmm15, %xmm1
    jae     .LnoPR
    mov     $1, %r11d
.LnoPR:

    test    %r11d, %r11d
    jz      .Lnormal

    mov     64(%rsp), %rcx
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%rcx)
    movsd   %xmm0, 8(%rcx)
    movsd   %xmm0, 16(%rcx)
    movsd   %xmm0, 24(%rcx)
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnextf

.Lnormal:
    movsd   128(%rsp), %xmm0
    mulsd   120(%rsp), %xmm0
    divsd   88(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 200(%rsp)

    movsd   184(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0
    divsd   144(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 208(%rsp)

    movsd   96(%rsp), %xmm0
    subsd   200(%rsp), %xmm0
    movsd   152(%rsp), %xmm1
    subsd   208(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    minsd   %xmm1, %xmm2
    movsd   %xmm2, 216(%rsp)

    movsd   96(%rsp), %xmm0
    addsd   200(%rsp), %xmm0
    movsd   152(%rsp), %xmm1
    addsd   208(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 224(%rsp)

    # u2L
    movsd   96(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   104(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   112(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0        # xmm0 = u2L

    movsd   88(%rsp), %xmm1      # rL
    movsd   %xmm1, 232(%rsp)
    movsd   96(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 240(%rsp)
    movsd   104(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 248(%rsp)
    movsd   112(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 256(%rsp)

    mulsd   %xmm1, %xmm0         # rL*u2L
    movsd   $0.5, %xmm2
    # can't load immediate directly; build 0.5 via bit pattern
    mov     $0x3FE0000000000000, %rax
    movq    %rax, %xmm2
    mulsd   %xmm2, %xmm0         # 0.5*rL*u2L
    addsd   136(%rsp), %xmm0     # + eL
    movsd   %xmm0, 264(%rsp)     # UL[4]

    # u2R
    movsd   152(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   160(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0        # u2R

    movsd   144(%rsp), %xmm1     # rR
    movsd   %xmm1, 272(%rsp)
    movsd   152(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 280(%rsp)
    movsd   160(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 288(%rsp)
    movsd   168(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 296(%rsp)

    mulsd   %xmm1, %xmm0
    mov     $0x3FE0000000000000, %rax
    movq    %rax, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   192(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)     # UR[4]

    # FL
    movsd   88(%rsp), %xmm0      # rL
    mulsd   96(%rsp), %xmm0      # rL*uL
    movsd   %xmm0, 312(%rsp)     # FL[0]
    movsd   %xmm0, %xmm1
    mulsd   96(%rsp), %xmm1      # FL0*uL
    addsd   120(%rsp), %xmm1     # + pL
    movsd   %xmm1, 320(%rsp)     # FL[1]
    movsd   %xmm0, %xmm1
    mulsd   104(%rsp), %xmm1     # FL0*vL
    movsd   %xmm1, 328(%rsp)     # FL[2]
    movsd   %xmm0, %xmm1
    mulsd   112(%rsp), %xmm1     # FL0*wL
    movsd   %xmm1, 336(%rsp)     # FL[3]
    movsd   264(%rsp), %xmm1     # UL[4]
    addsd   120(%rsp), %xmm1     # UL4+pL
    mulsd   96(%rsp), %xmm1      # *uL
    movsd   %xmm1, 344(%rsp)     # FL[4]

    # FR
    movsd   144(%rsp), %xmm0     # rR
    mulsd   152(%rsp), %xmm0     # rR*uR
    movsd   %xmm0, 352(%rsp)     # FR[0]
    movsd   %xmm0, %xmm1
    mulsd   152(%rsp), %xmm1
    addsd   176(%rsp), %xmm1
    movsd   %xmm1, 360(%rsp)     # FR[1]
    movsd   %xmm0, %xmm1
    mulsd   160(%rsp), %xmm1
    movsd   %xmm1, 368(%rsp)     # FR[2]
    movsd   %xmm0, %xmm1
    mulsd   168(%rsp), %xmm1
    movsd   %xmm1, 376(%rsp)     # FR[3]
    movsd   304(%rsp), %xmm1
    addsd   176(%rsp), %xmm1
    mulsd   152(%rsp), %xmm1
    movsd   %xmm1, 384(%rsp)     # FR[4]

    # ---- hybrid shock handling ----
    mov     40(%rsp), %rax       # hybrid
    test    %rax, %rax
    jz      .Lnothybrid
    mov     72(%rsp), %rax
    or      80(%rsp), %rax
    test    %rax, %rax
    jz      .Lnothybrid

    # hybrid HLL
    movsd   216(%rsp), %xmm0     # SL
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0         # compare SL with 0
    ja      .LhSLpos
    jmp     .LhSLnotpos
.LhSLpos:
    mov     64(%rsp), %rcx
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 0(%rcx)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnextf
.LhSLnotpos:
    movsd   224(%rsp), %xmm0     # SR
    pxor    %xmm1, %xmm1
    comisd  %xmm0, %xmm1         # compare 0 with SR : CF set if 0<SR; we want SR<0
    # SR<0  <=>  0 > SR <=> comisd(SR,0) with "SR<0" test: use comisd %xmm1(0), %xmm0(SR) then jb? Let's do straightforward:
    movsd   224(%rsp), %xmm0
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0         # compare SR(dest) with 0(src): sets CF if SR<0
    jb      .LhSRneg
    jmp     .Lhmid
.LhSRneg:
    mov     64(%rsp), %rcx
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 0(%rcx)
    movsd   360(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   368(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   376(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   384(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnextf
.Lhmid:
    movsd   224(%rsp), %xmm0     # SR
    movsd   216(%rsp), %xmm1     # SL
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2         # SR-SL
    movsd   %xmm2, 488(%rsp)     # denom

    mov     64(%rsp), %rcx
    mov     $0, %r11d
.Lhmidloop:
    # F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL)
    mov     %r11, %rax
    lea     312(%rsp,%rax,8), %rsi    # &FL[v]
    lea     352(%rsp,%rax,8), %rdi    # &FR[v]
    lea     232(%rsp,%rax,8), %r8     # &UL[v]
    lea     272(%rsp,%rax,8), %r9     # &UR[v]

    movsd   224(%rsp), %xmm0     # SR
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm0         # SR*FL[v]

    movsd   216(%rsp), %xmm1     # SL
    movsd   (%rdi), %xmm2
    mulsd   %xmm2, %xmm1         # SL*FR[v]

    subsd   %xmm1, %xmm0         # SR*FL - SL*FR

    movsd   224(%rsp), %xmm1
    mulsd   216(%rsp), %xmm1     # SR*SL
    movsd   (%r9), %xmm2
    subsd   (%r8), %xmm2         # UR-UL
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    divsd   488(%rsp), %xmm0
    movsd   %xmm0, (%rcx,%rax,8)

    inc     %r11
    cmp     $5, %r11
    jl      .Lhmidloop
    jmp     .Lnextf

.Lnothybrid:
    movsd   216(%rsp), %xmm0     # SL
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0         # CF set if SL<0
    jb      .Lnotgeq
    # SL >= 0
    mov     64(%rsp), %rcx
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 0(%rcx)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnextf
.Lnotgeq:
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    movsd   224(%rsp), %xmm0     # SR
    subsd   152(%rsp), %xmm0     # SR-uR
    movsd   %xmm0, %xmm2         # save (SR-uR)
    movsd   144(%rsp), %xmm1     # rR
    mulsd   152(%rsp), %xmm1     # rR*uR
    mulsd   %xmm2, %xmm1         # rR*uR*(SR-uR)

    movsd   216(%rsp), %xmm0     # SL
    subsd   96(%rsp), %xmm0      # SL-uL
    movsd   %xmm0, %xmm3          # save (SL-uL)
    movsd   88(%rsp), %xmm4       # rL
    mulsd   96(%rsp), %xmm4       # rL*uL
    mulsd   %xmm3, %xmm4          # rL*uL*(SL-uL)

    subsd   %xmm4, %xmm1          # numerator part
    addsd   120(%rsp), %xmm1      # + pL
    subsd   176(%rsp), %xmm1      # - pR     => numerator in xmm1

    movsd   144(%rsp), %xmm0      # rR
    mulsd   %xmm2, %xmm0          # rR*(SR-uR)
    movsd   88(%rsp), %xmm4       # rL
    mulsd   %xmm3, %xmm4          # rL*(SL-uL)
    subsd   %xmm4, %xmm0          # denominator

    divsd   %xmm0, %xmm1          # qs
    movsd   %xmm1, 392(%rsp)      # qs

    # nL = SL-uL (xmm3), dL = SL-qs, nR = SR-uR (xmm2), dR = SR-qs
    movsd   %xmm3, 400(%rsp)      # nL
    movsd   216(%rsp), %xmm0
    subsd   392(%rsp), %xmm0      # SL-qs
    movsd   %xmm0, 408(%rsp)      # dL
    movsd   %xmm2, 416(%rsp)      # nR
    movsd   224(%rsp), %xmm0
    subsd   392(%rsp), %xmm0      # SR-qs
    movsd   %xmm0, 424(%rsp)      # dR

    # ps = rL*nL*(qs-uL) + pL
    movsd   392(%rsp), %xmm0      # qs
    subsd   96(%rsp), %xmm0       # qs-uL
    mulsd   88(%rsp), %xmm0       # rL*(qs-uL)
    mulsd   400(%rsp), %xmm0      # *nL
    addsd   120(%rsp), %xmm0      # + pL
    movsd   %xmm0, 432(%rsp)      # ps

    movsd   392(%rsp), %xmm0      # qs
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0          # CF set if qs<0
    jb      .LqsNeg
    # qs >= 0 : use L side
    movsd   232(%rsp), %xmm0      # UL[0]
    mulsd   400(%rsp), %xmm0      # *nL
    divsd   408(%rsp), %xmm0      # /dL
    movsd   %xmm0, 440(%rsp)      # US[0]
    mulsd   392(%rsp), %xmm0      # US0*qs
    movsd   %xmm0, 448(%rsp)      # US[1]

    movsd   248(%rsp), %xmm0      # UL[2]
    mulsd   400(%rsp), %xmm0
    divsd   408(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)      # US[2]

    movsd   256(%rsp), %xmm0      # UL[3]
    mulsd   400(%rsp), %xmm0
    divsd   408(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)      # US[3]

    movsd   264(%rsp), %xmm0      # UL[4]
    mulsd   400(%rsp), %xmm0
    divsd   408(%rsp), %xmm0      # UL4*nL/dL
    movsd   432(%rsp), %xmm1      # ps
    mulsd   392(%rsp), %xmm1      # ps*qs
    movsd   120(%rsp), %xmm2      # pL
    mulsd   96(%rsp), %xmm2       # pL*uL
    subsd   %xmm2, %xmm1          # ps*qs - pL*uL
    divsd   408(%rsp), %xmm1      # /dL
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 472(%rsp)      # US[4]

    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 480(%rsp)      # S = SL

    mov     $232, %r12            # U base offset
    mov     $312, %r13            # FF base offset
    jmp     .LcomputeF

.LqsNeg:
    movsd   224(%rsp), %xmm0      # SR
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0          # CF set if SR<0
    jb      .LuseFR
    # SR >= 0: use R side
    movsd   272(%rsp), %xmm0      # UR[0]
    mulsd   416(%rsp), %xmm0      # *nR
    divsd   424(%rsp), %xmm0      # /dR
    movsd   %xmm0, 440(%rsp)      # US[0]
    mulsd   392(%rsp), %xmm0      # US0*qs
    movsd   %xmm0, 448(%rsp)      # US[1]

    movsd   288(%rsp), %xmm0      # UR[2]
    mulsd   416(%rsp), %xmm0
    divsd   424(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)

    movsd   296(%rsp), %xmm0      # UR[3]
    mulsd   416(%rsp), %xmm0
    divsd   424(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)

    movsd   304(%rsp), %xmm0      # UR[4]
    mulsd   416(%rsp), %xmm0
    divsd   424(%rsp), %xmm0
    movsd   432(%rsp), %xmm1      # ps
    mulsd   392(%rsp), %xmm1      # ps*qs
    movsd   176(%rsp), %xmm2      # pR
    mulsd   152(%rsp), %xmm2      # pR*uR
    subsd   %xmm2, %xmm1
    divsd   424(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 472(%rsp)      # US[4]

    movsd   224(%rsp), %xmm0
    movsd   %xmm0, 480(%rsp)      # S = SR

    mov     $272, %r12
    mov     $352, %r13
    jmp     .LcomputeF

.LuseFR:
    mov     64(%rsp), %rcx
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 0(%rcx)
    movsd   360(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   368(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   376(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   384(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnextf

.LcomputeF:
    # F[v] = FF[v] + S*(US[v]-U[v])
    mov     64(%rsp), %rcx
    xor     %r11, %r11
.LcomputeFloop:
    mov     %r11, %rax
    movsd   440(%rsp,%rax,8), %xmm0   # US[v]
    movsd   (%rsp,%r12,1), %xmm1       # placeholder, fixed below
    # need U[v] at offset r12 + 8*v, FF[v] at offset r13 + 8*v
    lea     (%r12,%rax,8), %r8d
    movsd   232(%rsp), %xmm1           # dummy to avoid unused warnings (not needed)
    movslq  %r8d, %r8
    movsd   (%rsp,%r8), %xmm1          # U[v]
    subsd   %xmm1, %xmm0                # US[v]-U[v]
    mulsd   480(%rsp), %xmm0            # S*(US-U)

    lea     (%r13,%rax,8), %r9d
    movslq  %r9d, %r9
    movsd   (%rsp,%r9), %xmm1           # FF[v]
    addsd   %xmm1, %xmm0

    movsd   %xmm0, (%rcx,%rax,8)

    inc     %r11
    cmp     $5, %r11
    jl      .LcomputeFloop

.Lnextf:
    mov     56(%rsp), %r10
    inc     %r10
    jmp     .Lloop

.Ldone:
    mov     %rbp, %rbp   # noop
    add     $600, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spark_riemann, .-spark_riemann
