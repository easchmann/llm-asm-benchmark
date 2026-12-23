# x86-64 (System V) implementation of
#   void spark_riemann(long n, const double *qm, const double *qp,
#                      const long *shock, long hybrid, double tiny, double *flux);
#
# Register usage at entry:
#   rdi  = n           r8  = hybrid        xmm0 = tiny
#   rsi  = qm          r9  = flux
#   rdx  = qp          rcx = shock
#
# Stack temporaries (rsp is 16-byte aligned after the frame is set up):
#   rsp+0    UL[5]      (UL[0..4] at 0,8,16,24,32)
#   rsp+64   UR[5]      (64,72,80,88,96)
#   rsp+128  FL[5]      (128,136,144,152,160)
#   rsp+192  FR[5]      (192,200,208,216,224)
#   rsp+256  US[5]      (256,264,272,280,288)
#   rsp+320  S, n, d, pu, qs, ps       (320,328,336,344,352,360)
#
# xmm14 = 0.0 ,  xmm15 = tiny   (kept for the whole loop)

        .text
        .p2align 4
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        vxorpd  %xmm14, %xmm14, %xmm14        # zero
        vmovapd %xmm0, %xmm15                 # tiny
        subq    $408, %rsp
        leaq    1(%rdi), %rdi                 # iterations = n+1  (faces 0..n)
        addq    $56, %rsi                     # R = qm + 7*(0+1)  -> qm[7*(f+1)]

        .p2align 4
.Lloop:
        # ---------- tiny / positivity test ----------
        vmovsd  (%rdx), %xmm0                 # rL
        vcomisd %xmm0, %xmm15                 # flags: tiny ? rL
        jbe     .Lok1
        vcomisd %xmm14, %xmm0                 # rL ? 0
        jbe     .Lok1
        jmp     .Lzeroout
.Lok1:
        vmovsd  32(%rdx), %xmm0               # pL
        vcomisd %xmm0, %xmm15
        jbe     .Lok2
        vcomisd %xmm14, %xmm0
        jbe     .Lok2
        jmp     .Lzeroout
.Lok2:
        vmovsd  (%rsi), %xmm0                 # rR
        vcomisd %xmm0, %xmm15
        jbe     .Lok3
        vcomisd %xmm14, %xmm0
        jbe     .Lok3
        jmp     .Lzeroout
.Lok3:
        vmovsd  32(%rsi), %xmm0               # pR
        vcomisd %xmm0, %xmm15
        jbe     .Lok4
        vcomisd %xmm14, %xmm0
        jbe     .Lok4
        jmp     .Lzeroout
.Lok4:
        # ---------- sound speeds ----------
        vmovsd  40(%rdx), %xmm0               # gL
        vmulsd  32(%rdx), %xmm0, %xmm0        # gL*pL
        vdivsd  (%rdx), %xmm0, %xmm0          # (gL*pL)/rL
        vsqrtsd %xmm0, %xmm0                  # cL

        vmovsd  40(%rsi), %xmm1               # gR
        vmulsd  32(%rsi), %xmm1, %xmm1        # gR*pR
        vdivsd  (%rsi), %xmm1, %xmm1          # (gR*pR)/rR
        vsqrtsd %xmm1, %xmm1                  # cR

        # ---------- wave speed estimates ----------
        vmovsd  8(%rdx), %xmm2                # uL
        vmovsd  8(%rsi), %xmm3                # uR
        vsubsd  %xmm0, %xmm2, %xmm4           # uL - cL
        vsubsd  %xmm1, %xmm3, %xmm5           # uR - cR
        vminsd  %xmm5, %xmm4, %xmm10          # SL = min(uL-cL, uR-cR)
        vaddsd  %xmm0, %xmm2, %xmm4           # uL + cL
        vaddsd  %xmm1, %xmm3, %xmm5           # uR + cR
        vmaxsd  %xmm5, %xmm4, %xmm11          # SR = max(uL+cL, uR+cR)

        # ---------- left state and left flux ----------
        vmovsd  8(%rdx), %xmm2                # uL
        vmulsd  %xmm2, %xmm2, %xmm6           # uL^2
        vmovsd  16(%rdx), %xmm3               # vyL
        vmulsd  %xmm3, %xmm3, %xmm7           # vyL^2
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  24(%rdx), %xmm4               # vzL
        vmulsd  %xmm4, %xmm4, %xmm7           # vzL^2
        vaddsd  %xmm7, %xmm6, %xmm6           # u2L

        vmovsd  (%rdx), %xmm5                 # rL
        vmovsd  %xmm5, (%rsp)                 # UL[0]

        vmulsd  %xmm2, %xmm5, %xmm8           # rL*uL = UL[1] = FL[0]
        vmovsd  %xmm8, 8(%rsp)
        vmovsd  %xmm8, 128(%rsp)

        vmulsd  %xmm3, %xmm5, %xmm9           # UL[2]
        vmovsd  %xmm9, 16(%rsp)

        vmulsd  %xmm4, %xmm5, %xmm12          # UL[3]
        vmovsd  %xmm12, 24(%rsp)

        vmovsd  .Lhalf(%rip), %xmm13
        vmulsd  %xmm5, %xmm13, %xmm13         # 0.5*rL
        vmulsd  %xmm6, %xmm13, %xmm13         # (0.5*rL)*u2L
        vmovsd  48(%rdx), %xmm0               # eL
        vaddsd  %xmm0, %xmm13, %xmm13         # UL[4]
        vmovsd  %xmm13, 32(%rsp)

        vmulsd  %xmm2, %xmm8, %xmm0           # FL[0]*uL
        vmovsd  32(%rdx), %xmm7               # pL
        vaddsd  %xmm7, %xmm0, %xmm0           # FL[1]
        vmovsd  %xmm0, 136(%rsp)

        vmulsd  %xmm3, %xmm8, %xmm0           # FL[2]
        vmovsd  %xmm0, 144(%rsp)

        vmulsd  %xmm4, %xmm8, %xmm0           # FL[3]
        vmovsd  %xmm0, 152(%rsp)

        vaddsd  %xmm7, %xmm13, %xmm0          # UL[4]+pL
        vmulsd  %xmm2, %xmm0, %xmm0           # FL[4]
        vmovsd  %xmm0, 160(%rsp)

        # ---------- right state and right flux ----------
        vmovsd  8(%rsi), %xmm2                # uR
        vmulsd  %xmm2, %xmm2, %xmm6
        vmovsd  16(%rsi), %xmm3               # vyR
        vmulsd  %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  24(%rsi), %xmm4               # vzR
        vmulsd  %xmm4, %xmm4, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6           # u2R

        vmovsd  (%rsi), %xmm5                 # rR
        vmovsd  %xmm5, 64(%rsp)               # UR[0]

        vmulsd  %xmm2, %xmm5, %xmm8           # rR*uR = UR[1] = FR[0]
        vmovsd  %xmm8, 72(%rsp)
        vmovsd  %xmm8, 192(%rsp)

        vmulsd  %xmm3, %xmm5, %xmm9           # UR[2]
        vmovsd  %xmm9, 80(%rsp)

        vmulsd  %xmm4, %xmm5, %xmm12          # UR[3]
        vmovsd  %xmm12, 88(%rsp)

        vmovsd  .Lhalf(%rip), %xmm13
        vmulsd  %xmm5, %xmm13, %xmm13         # 0.5*rR
        vmulsd  %xmm6, %xmm13, %xmm13
        vmovsd  48(%rsi), %xmm0               # eR
        vaddsd  %xmm0, %xmm13, %xmm13         # UR[4]
        vmovsd  %xmm13, 96(%rsp)

        vmulsd  %xmm2, %xmm8, %xmm0           # FR[0]*uR
        vmovsd  32(%rsi), %xmm7               # pR
        vaddsd  %xmm7, %xmm0, %xmm0           # FR[1]
        vmovsd  %xmm0, 200(%rsp)

        vmulsd  %xmm3, %xmm8, %xmm0           # FR[2]
        vmovsd  %xmm0, 208(%rsp)

        vmulsd  %xmm4, %xmm8, %xmm0           # FR[3]
        vmovsd  %xmm0, 216(%rsp)

        vaddsd  %xmm7, %xmm13, %xmm0          # UR[4]+pR
        vmulsd  %xmm2, %xmm0, %xmm0           # FR[4]
        vmovsd  %xmm0, 224(%rsp)

        # ---------- hybrid / shock branch ----------
        test    %r8, %r8
        jz      .Lnohyb
        movq    (%rcx), %rax                  # shock[f]
        orq     8(%rcx), %rax                 # shock[f] || shock[f+1]
        jnz     .Lhybrid
.Lnohyb:
        vcomisd %xmm14, %xmm10                # SL ? 0
        jae     .LuseFL                       # SL >= 0.0  -> FL

        # ---------- four state solver ----------
.Lmainqs:
        vmovsd  8(%rdx), %xmm4                # uL
        vmovsd  (%rdx), %xmm2                 # rL
        vsubsd  %xmm4, %xmm10, %xmm0          # nL = SL - uL
        vmovsd  8(%rsi), %xmm5                # uR
        vmovsd  (%rsi), %xmm3                 # rR
        vsubsd  %xmm5, %xmm11, %xmm1          # nR = SR - uR
        vmovsd  32(%rdx), %xmm6               # pL
        vmovsd  32(%rsi), %xmm7               # pR

        vmulsd  %xmm4, %xmm2, %xmm8           # rL*uL
        vmulsd  %xmm0, %xmm8, %xmm8           # rL*uL*nL
        vmulsd  %xmm5, %xmm3, %xmm9           # rR*uR
        vmulsd  %xmm1, %xmm9, %xmm9           # rR*uR*nR

        vmulsd  %xmm0, %xmm2, %xmm12          # rL*nL
        vmulsd  %xmm1, %xmm3, %xmm13          # rR*nR
        vsubsd  %xmm12, %xmm13, %xmm13        # den = rR*nR - rL*nL

        vsubsd  %xmm8, %xmm9, %xmm9           # rR*uR*nR - rL*uL*nL
        vaddsd  %xmm6, %xmm9, %xmm9           # + pL
        vsubsd  %xmm7, %xmm9, %xmm9           # - pR  -> num
        vdivsd  %xmm13, %xmm9, %xmm13         # qs = num / den

        vsubsd  %xmm4, %xmm13, %xmm8          # qs - uL
        vmulsd  %xmm8, %xmm12, %xmm8          # (rL*nL)*(qs-uL)
        vaddsd  %xmm6, %xmm8, %xmm8           # ps

        vmulsd  %xmm4, %xmm6, %xmm6           # puL = pL*uL
        vmulsd  %xmm5, %xmm7, %xmm7           # puR = pR*uR

        vsubsd  %xmm13, %xmm10, %xmm9         # dL = SL - qs
        vsubsd  %xmm13, %xmm11, %xmm12        # dR = SR - qs

        vcomisd %xmm14, %xmm13                # qs ? 0
        jae     .Lqpos
        vcomisd %xmm14, %xmm11                # SR ? 0
        jae     .Lqneg
        jmp     .LuseFR

        # ---------- hybrid HLL path ----------
.Lhybrid:
        vcomisd %xmm14, %xmm10                # SL ? 0
        ja      .LuseFL                       # SL > 0 -> FL
        vcomisd %xmm11, %xmm14                # 0 ? SR
        ja      .LuseFR                       # SR < 0 -> FR

        # HLL blend: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
.Lhll:
        vmulsd  %xmm11, %xmm10, %xmm0         # t = SR*SL
        vmovddup %xmm0, %xmm4
        vsubsd  %xmm10, %xmm11, %xmm0         # d = SR - SL
        vmovddup %xmm0, %xmm5
        vmovddup %xmm10, %xmm2                # [SL SL]
        vmovddup %xmm11, %xmm3                # [SR SR]

        vmovupd 128(%rsp), %xmm0              # FL[0..1]
        vmulpd  %xmm3, %xmm0, %xmm0           # SR*FL
        vmovupd 192(%rsp), %xmm1              # FR[0..1]
        vmulpd  %xmm2, %xmm1, %xmm1           # SL*FR
        vsubpd  %xmm1, %xmm0, %xmm0
        vmovupd 64(%rsp), %xmm6               # UR[0..1]
        vmovupd (%rsp), %xmm7                 # UL[0..1]
        vsubpd  %xmm7, %xmm6, %xmm6           # UR-UL
        vmulpd  %xmm4, %xmm6, %xmm6           # (SR*SL)*(UR-UL)
        vaddpd  %xmm6, %xmm0, %xmm0
        vdivpd  %xmm5, %xmm0, %xmm0           # /(SR-SL)
        vmovupd %xmm0, (%r9)

        vmovupd 144(%rsp), %xmm0              # FL[2..3]
        vmulpd  %xmm3, %xmm0, %xmm0
        vmovupd 208(%rsp), %xmm1              # FR[2..3]
        vmulpd  %xmm2, %xmm1, %xmm1
        vsubpd  %xmm1, %xmm0, %xmm0
        vmovupd 80(%rsp), %xmm6               # UR[2..3]
        vmovupd 16(%rsp), %xmm7               # UL[2..3]
        vsubpd  %xmm7, %xmm6, %xmm6
        vmulpd  %xmm4, %xmm6, %xmm6
        vaddpd  %xmm6, %xmm0, %xmm0
        vdivpd  %xmm5, %xmm0, %xmm0
        vmovupd %xmm0, 16(%r9)

        vmovsd  160(%rsp), %xmm0              # FL[4]
        vmulsd  %xmm3, %xmm0, %xmm0           # SR*FL[4]
        vmovsd  224(%rsp), %xmm1              # FR[4]
        vmulsd  %xmm2, %xmm1, %xmm1           # SL*FR[4]
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  96(%rsp), %xmm6               # UR[4]
        vmovsd  32(%rsp), %xmm7               # UL[4]
        vsubsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0
        vdivsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, 32(%r9)
        jmp     .Lend_iter

        # ---------- star state left (qs >= 0) ----------
.Lqpos:
        leaq    (%rsp), %r10                  # U  = UL
        leaq    128(%rsp), %r11               # FF = FL
        vmovsd  %xmm10, 320(%rsp)             # S  = SL
        vmovsd  %xmm0, 328(%rsp)              # n  = nL
        vmovsd  %xmm9, 336(%rsp)              # d  = dL
        vmovsd  %xmm6, 344(%rsp)              # pu = puL
        vmovsd  %xmm13, 352(%rsp)             # qs
        vmovsd  %xmm8, 360(%rsp)              # ps
        jmp     .LdoFlux

        # ---------- star state right ----------
.Lqneg:
        leaq    64(%rsp), %r10                # U  = UR
        leaq    192(%rsp), %r11               # FF = FR
        vmovsd  %xmm11, 320(%rsp)             # S  = SR
        vmovsd  %xmm1, 328(%rsp)              # n  = nR
        vmovsd  %xmm12, 336(%rsp)             # d  = dR
        vmovsd  %xmm7, 344(%rsp)              # pu = puR
        vmovsd  %xmm13, 352(%rsp)             # qs
        vmovsd  %xmm8, 360(%rsp)              # ps
        # fall through

        # ---------- common star-flux assembly ----------
.LdoFlux:
        vmovsd  (%r10), %xmm0                 # U[0]
        vmulsd  328(%rsp), %xmm0, %xmm0       # * n
        vdivsd  336(%rsp), %xmm0, %xmm0       # / d
        vmovsd  %xmm0, 256(%rsp)              # US[0]

        vmovsd  352(%rsp), %xmm1              # qs
        vmulsd  %xmm0, %xmm1, %xmm1           # US[0]*qs
        vmovsd  %xmm1, 264(%rsp)              # US[1]

        vmovsd  16(%r10), %xmm2
        vmulsd  328(%rsp), %xmm2, %xmm2
        vdivsd  336(%rsp), %xmm2, %xmm2
        vmovsd  %xmm2, 272(%rsp)              # US[2]

        vmovsd  24(%r10), %xmm3
        vmulsd  328(%rsp), %xmm3, %xmm3
        vdivsd  336(%rsp), %xmm3, %xmm3
        vmovsd  %xmm3, 280(%rsp)              # US[3]

        vmovsd  32(%r10), %xmm4
        vmulsd  328(%rsp), %xmm4, %xmm4
        vdivsd  336(%rsp), %xmm4, %xmm4       # (U[4]*n)/d
        vmovsd  352(%rsp), %xmm5              # qs
        vmulsd  360(%rsp), %xmm5, %xmm5       # ps*qs
        vsubsd  344(%rsp), %xmm5, %xmm5       # ps*qs - pu
        vdivsd  336(%rsp), %xmm5, %xmm5       # /d
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, 288(%rsp)              # US[4]

        vmovsd  336(%rsp), %xmm6
        vmovddup %xmm6, %xmm6                 # [d d]
        vmovsd  320(%rsp), %xmm7
        vmovddup %xmm7, %xmm7                 # [S S]

        vmovupd 256(%rsp), %xmm0              # US[0..1]
        vmovupd (%r10), %xmm1                 # U[0..1]
        vsubpd  %xmm1, %xmm0, %xmm0
        vmulpd  %xmm7, %xmm0, %xmm0           # S*(US-U)
        vmovupd (%r11), %xmm1                 # FF[0..1]
        vaddpd  %xmm0, %xmm1, %xmm0
        vmovupd %xmm0, (%r9)

        vmovupd 272(%rsp), %xmm0              # US[2..3]
        vmovupd 16(%r10), %xmm1               # U[2..3]
        vsubpd  %xmm1, %xmm0, %xmm0
        vmulpd  %xmm7, %xmm0, %xmm0
        vmovupd 16(%r11), %xmm1               # FF[2..3]
        vaddpd  %xmm0, %xmm1, %xmm0
        vmovupd %xmm0, 16(%r9)

        vmovsd  288(%rsp), %xmm0              # US[4]
        vmovsd  32(%r10), %xmm1               # U[4]
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  32(%r11), %xmm1               # FF[4]
        vaddsd  %xmm0, %xmm1, %xmm0
        vmovsd  %xmm0, 32(%r9)
        jmp     .Lend_iter

        # ---------- trivial flux choices ----------
.LuseFL:
        vmovupd 128(%rsp), %ymm0              # FL[0..3]
        vmovupd %ymm0, (%r9)
        vmovsd  160(%rsp), %xmm1              # FL[4]
        vmovsd  %xmm1, 32(%r9)
        jmp     .Lend_iter

.LuseFR:
        vmovupd 192(%rsp), %ymm0              # FR[0..3]
        vmovupd %ymm0, (%r9)
        vmovsd  224(%rsp), %xmm1              # FR[4]
        vmovsd  %xmm1, 32(%r9)
        jmp     .Lend_iter

.Lzeroout:
        vmovsd  %xmm14, (%r9)
        vmovsd  %xmm14, 8(%r9)
        vmovsd  %xmm14, 16(%r9)
        vmovsd  %xmm14, 24(%r9)
        vmovsd  %xmm14, 32(%r9)
        # fall through

        # ---------- next face ----------
.Lend_iter:
        addq    $56, %rdx                     # L = qm? -> qp + 7*f
        addq    $56, %rsi                     # R = qm + 7*(f+1)
        addq    $8, %rcx                      # shock[f]
        addq    $40, %r9                      # flux[5*f]
        decq    %rdi                          # n+1 faces
        jnz     .Lloop

        vzeroupper
        addq    $408, %rsp
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align 8
.Lhalf: .double 0.5
