# spark_riemann — HLLC/HLLE Riemann flux (x86-64, GNU as, AT&T)
#
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux);
#
# entry: rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
#        xmm0 = tiny, r9 = flux
#
# stack frame:
#    0   U_L[0..3]   (32 bytes) |   32  U_L[4]
#   40   U_R[0..3]              |   72  U_R[4]
#   80   F_L[0..3]              |  112  F_L[4]
#  120   F_R[0..3]              |  152  F_R[4]
#  160   tiny | 168 0.5 | 176 S | 184 qs | 192 ps | 200 1.0 | 208 scratch

    .text
    .p2align 4
    .globl  spark_riemann
    .type   spark_riemann, @function
spark_riemann:
    subq    $224, %rsp

    movabsq $0x3fe0000000000000, %r11      # 0.5
    movq    %r11, 168(%rsp)
    movabsq $0x3ff0000000000000, %r11      # 1.0
    movq    %r11, 200(%rsp)
    vmovsd  %xmm0, 160(%rsp)               # tiny

    leaq    1(%rdi), %rdi                  # loop count = n+1
    movq    %rcx, %r10                     # shock base
    movq    %rdx, %rax                     # left state base  (qp + 56f)
    leaq    56(%rsi), %rcx                 # right state base (qm + 56(f+1))

.Lloop:
    # ---------------- tiny test ----------------
    vmovsd      0(%rax), %xmm1             # rhoL
    vmovsd      32(%rax), %xmm2            # pL
    vmovsd      0(%rcx), %xmm3             # rhoR
    vmovsd      32(%rcx), %xmm4            # pR
    vunpcklpd   %xmm2, %xmm1, %xmm1        # (rhoL, pL)
    vunpcklpd   %xmm4, %xmm3, %xmm3        # (rhoR, pR)
    vinsertf128 $1, %xmm3, %ymm1, %ymm1    # (rhoL, pL, rhoR, pR)
    vbroadcastsd 160(%rsp), %ymm0          # tiny x4
    vxorpd      %ymm2, %ymm2, %ymm2        # 0
    vcmpltpd    %ymm0, %ymm1, %ymm3        # x < tiny
    vcmpnlepd   %ymm2, %ymm1, %ymm4        # x > 0
    vandpd      %ymm4, %ymm3, %ymm3
    vmovmskpd   %ymm3, %edx
    testl       $15, %edx
    jne         .Lzero

    # ---------------- primitives ----------------
    vmovupd     0(%rax), %ymm1             # (rhoL,uL,vL,wL)
    vmovsd      32(%rax), %xmm2            # pL
    vmovsd      40(%rax), %xmm3            # gammaL
    vmovsd      48(%rax), %xmm4            # eL
    vmovupd     0(%rcx), %ymm5             # (rhoR,uR,vR,wR)
    vmovsd      32(%rcx), %xmm6            # pR
    vmovsd      40(%rcx), %xmm7            # gammaR
    vmovsd      48(%rcx), %xmm8            # eR

    # ---------------- sound speeds ----------------
    vdivsd      %xmm1, %xmm2, %xmm9        # pL/rhoL
    vmulsd      %xmm3, %xmm9, %xmm9
    vsqrtsd     %xmm9, %xmm9, %xmm9        # csL
    vdivsd      %xmm5, %xmm6, %xmm10       # pR/rhoR
    vmulsd      %xmm7, %xmm10, %xmm10
    vsqrtsd     %xmm10, %xmm10, %xmm10     # csR

    # ---------------- total energies ----------------
    vmovsd      8(%rax), %xmm15
    vmulsd      %xmm15, %xmm15, %xmm15
    vmovsd      16(%rax), %xmm3
    vmulsd      %xmm3, %xmm3, %xmm3
    vaddsd      %xmm3, %xmm15, %xmm15
    vmovsd      24(%rax), %xmm3
    vmulsd      %xmm3, %xmm3, %xmm3
    vaddsd      %xmm3, %xmm15, %xmm15
    vmulsd      %xmm1, %xmm15, %xmm15      # *rhoL
    vmulsd      168(%rsp), %xmm15, %xmm15  # *0.5
    vaddsd      %xmm4, %xmm15, %xmm11      # E_L

    vmovsd      8(%rcx), %xmm15
    vmulsd      %xmm15, %xmm15, %xmm15
    vmovsd      16(%rcx), %xmm3
    vmulsd      %xmm3, %xmm3, %xmm3
    vaddsd      %xmm3, %xmm15, %xmm15
    vmovsd      24(%rcx), %xmm3
    vmulsd      %xmm3, %xmm3, %xmm3
    vaddsd      %xmm3, %xmm15, %xmm15
    vmulsd      %xmm5, %xmm15, %xmm15      # *rhoR
    vmulsd      168(%rsp), %xmm15, %xmm15  # *0.5
    vaddsd      %xmm8, %xmm15, %xmm12      # E_R

    # ------------- conserved & physical flux -------------
    vbroadcastsd 0(%rax), %ymm3            # rhoL x4
    vbroadcastsd 200(%rsp), %ymm7          # 1.0 x4
    vblendpd    $1, %ymm7, %ymm1, %ymm1    # (1,uL,vL,wL)
    vmulpd      %ymm3, %ymm1, %ymm4        # U_L[0..3]
    vmovupd     %ymm4, 0(%rsp)
    vmovsd      %xmm11, 32(%rsp)           # U_L[4]

    vxorpd      %ymm3, %ymm3, %ymm3        # 0
    vbroadcastsd 8(%rax), %ymm7            # uL x4
    vmulpd      %ymm7, %ymm4, %ymm8        # uL*U_L
    vbroadcastsd 32(%rax), %ymm7           # pL x4
    vblendpd    $2, %ymm7, %ymm3, %ymm3    # (0,pL,0,0)
    vaddpd      %ymm3, %ymm8, %ymm8        # F_L[0..3]
    vmovupd     %ymm8, 80(%rsp)
    vaddsd      %xmm2, %xmm11, %xmm3       # E_L + pL
    vmulsd      8(%rax), %xmm3, %xmm3      # *(uL)
    vmovsd      %xmm3, 112(%rsp)           # F_L[4]

    vbroadcastsd 0(%rcx), %ymm3            # rhoR x4
    vbroadcastsd 200(%rsp), %ymm7          # 1.0 x4
    vblendpd    $1, %ymm7, %ymm5, %ymm5    # (1,uR,vR,wR)
    vmulpd      %ymm3, %ymm5, %ymm4        # U_R[0..3]
    vmovupd     %ymm4, 40(%rsp)
    vmovsd      %xmm12, 72(%rsp)           # U_R[4]

    vxorpd      %ymm3, %ymm3, %ymm3        # 0
    vbroadcastsd 8(%rcx), %ymm7            # uR x4
    vmulpd      %ymm7, %ymm4, %ymm8        # uR*U_R
    vbroadcastsd 32(%rcx), %ymm7           # pR x4
    vblendpd    $2, %ymm7, %ymm3, %ymm3    # (0,pR,0,0)
    vaddpd      %ymm3, %ymm8, %ymm8        # F_R[0..3]
    vmovupd     %ymm8, 120(%rsp)
    vaddsd      %xmm6, %xmm12, %xmm3       # E_R + pR
    vmulsd      8(%rcx), %xmm3, %xmm3      # *(uR)
    vmovsd      %xmm3, 152(%rsp)           # F_R[4]

    # ---------------- wave speeds ----------------
    vmovsd      8(%rax), %xmm7             # uL
    vmovsd      8(%rcx), %xmm8             # uR
    vsubsd      %xmm9, %xmm7, %xmm3        # uL - csL
    vsubsd      %xmm10, %xmm8, %xmm4       # uR - csR
    vaddsd      %xmm9, %xmm7, %xmm7        # uL + csL
    vaddsd      %xmm10, %xmm8, %xmm8       # uR + csR
    vminsd      %xmm4, %xmm3, %xmm13       # SL
    vmaxsd      %xmm8, %xmm7, %xmm14       # SR

    # ---------------- scheme selection ----------------
    testq       %r8, %r8
    je          .Lhllc
    movq        (%r10), %rsi               # shock of cell f-1
    orq         8(%r10), %rsi              # shock of cell f
    je          .Lhllc

    # ================= HLLE =================
    vxorpd      %xmm0, %xmm0, %xmm0
    vucomisd    %xmm0, %xmm13              # SL ?
    ja          .LfluxFL                   # SL > 0  -> left flux
    vucomisd    %xmm0, %xmm14              # SR ?
    jb          .LfluxFR                   # SR < 0  -> right flux

    vsubsd      %xmm13, %xmm14, %xmm15     # SR - SL
    vmulsd      %xmm13, %xmm14, %xmm12     # SR*SL
    vmovsd      %xmm14, 208(%rsp)
    vbroadcastsd 208(%rsp), %ymm0          # SR x4
    vmovsd      %xmm13, 208(%rsp)
    vbroadcastsd 208(%rsp), %ymm1          # SL x4
    vmovsd      %xmm12, 208(%rsp)
    vbroadcastsd 208(%rsp), %ymm2          # SR*SL x4

    vmovupd     80(%rsp), %ymm3            # F_L
    vmovupd     120(%rsp), %ymm4           # F_R
    vmovupd     40(%rsp), %ymm5            # U_R
    vmovupd     0(%rsp), %ymm6             # U_L
    vmulpd      %ymm0, %ymm3, %ymm3        # SR*F_L
    vmulpd      %ymm1, %ymm4, %ymm4        # SL*F_R
    vsubpd      %ymm4, %ymm3, %ymm3        # SR*F_L - SL*F_R
    vsubpd      %ymm6, %ymm5, %ymm5        # U_R - U_L
    vmulpd      %ymm2, %ymm5, %ymm5        # SR*SL*(U_R-U_L)
    vaddpd      %ymm5, %ymm3, %ymm3
    vmovsd      %xmm15, 208(%rsp)
    vbroadcastsd 208(%rsp), %ymm4          # (SR-SL) x4
    vdivpd      %ymm4, %ymm3, %ymm3
    vmovupd     %ymm3, (%r9)

    vmovsd      112(%rsp), %xmm3           # F_L[4]
    vmulsd      %xmm14, %xmm3, %xmm3       # SR*F_L[4]
    vmovsd      152(%rsp), %xmm4           # F_R[4]
    vmulsd      %xmm13, %xmm4, %xmm4       # SL*F_R[4]
    vsubsd      %xmm4, %xmm3, %xmm3
    vmovsd      32(%rsp), %xmm5            # U_L[4]
    vmulsd      %xmm12, %xmm5, %xmm5       # SR*SL*U_L[4]
    vmovsd      72(%rsp), %xmm6            # U_R[4]
    vmulsd      %xmm12, %xmm6, %xmm6       # SR*SL*U_R[4]
    vsubsd      %xmm5, %xmm6, %xmm6
    vaddsd      %xmm6, %xmm3, %xmm3
    vdivsd      %xmm15, %xmm3, %xmm3
    vmovsd      %xmm3, 32(%r9)
    jmp         .Lnext

    # ================= HLLC =================
.Lhllc:
    vxorpd      %xmm0, %xmm0, %xmm0
    vucomisd    %xmm0, %xmm13              # SL ?
    jae         .LfluxFL                   # SL >= 0 -> left flux

    vmovsd      0(%rax), %xmm3             # rhoL
    vmovsd      8(%rax), %xmm4             # uL
    vmovsd      32(%rax), %xmm5            # pL
    vmovsd      0(%rcx), %xmm6             # rhoR
    vmovsd      8(%rcx), %xmm7             # uR
    vmovsd      32(%rcx), %xmm8            # pR

    vsubsd      %xmm4, %xmm13, %xmm9       # SL - uL
    vsubsd      %xmm7, %xmm14, %xmm10      # SR - uR
    vmulsd      %xmm3, %xmm9, %xmm11       # rhoL(SL-uL)
    vmulsd      %xmm6, %xmm10, %xmm12      # rhoR(SR-uR)
    vmulsd      %xmm4, %xmm11, %xmm3       # rhoL uL (SL-uL)
    vmulsd      %xmm7, %xmm12, %xmm4       # rhoR uR (SR-uR)
    vsubsd      %xmm3, %xmm4, %xmm4
    vaddsd      %xmm5, %xmm4, %xmm4
    vsubsd      %xmm8, %xmm4, %xmm4        # numerator
    vsubsd      %xmm11, %xmm12, %xmm6      # denominator
    vdivsd      %xmm6, %xmm4, %xmm4        # qs

    vmovsd      8(%rax), %xmm3             # uL
    vsubsd      %xmm3, %xmm4, %xmm6        # qs - uL
    vmulsd      %xmm11, %xmm6, %xmm6       # rhoL(SL-uL)(qs-uL)
    vaddsd      %xmm5, %xmm6, %xmm5        # ps

    vmovsd      %xmm4, 184(%rsp)           # qs
    vmovsd      %xmm5, 192(%rsp)           # ps

    vxorpd      %xmm0, %xmm0, %xmm0
    vucomisd    %xmm0, %xmm4               # qs ?
    jae         .LstarL
    vucomisd    %xmm0, %xmm14              # SR ?
    jae         .LstarR
    jmp         .LfluxFR                   # SR < 0 -> right flux

.LstarL:
    vmovsd      %xmm13, 176(%rsp)          # S = SL
    movq        %rax, %rsi                 # left primitives
    leaq        80(%rsp), %rdx             # F_L
    movq        %rsp, %r11                 # U_L
    jmp         .Lstar

.LstarR:
    vmovsd      %xmm14, 176(%rsp)          # S = SR
    movq        %rcx, %rsi                 # right primitives
    leaq        120(%rsp), %rdx            # F_R
    leaq        40(%rsp), %r11             # U_R
    jmp         .Lstar

    # ---- star state flux: F + S*(Ustar - U) ----
.Lstar:
    vmovsd      176(%rsp), %xmm13          # S
    vmovsd      184(%rsp), %xmm4           # qs
    vmovsd      192(%rsp), %xmm5           # ps
    vmovsd      8(%rsi), %xmm3             # u
    vsubsd      %xmm4, %xmm13, %xmm6       # S - qs
    vsubsd      %xmm3, %xmm13, %xmm7       # S - u
    vdivsd      %xmm6, %xmm7, %xmm8        # r = (S-u)/(S-qs)
    vmovsd      0(%rsi), %xmm9             # rho
    vmulsd      %xmm8, %xmm9, %xmm10       # rho*r

    vsubsd      %xmm9, %xmm10, %xmm11      # Ustar0 - U0
    vmulsd      %xmm13, %xmm11, %xmm11
    vmovsd      0(%rdx), %xmm12
    vaddsd      %xmm11, %xmm12, %xmm12
    vmovsd      %xmm12, 0(%r9)

    vmulsd      %xmm4, %xmm10, %xmm11      # rho*r*qs
    vmulsd      %xmm3, %xmm9, %xmm12       # rho*u
    vsubsd      %xmm12, %xmm11, %xmm11
    vmulsd      %xmm13, %xmm11, %xmm11
    vmovsd      8(%rdx), %xmm12
    vaddsd      %xmm11, %xmm12, %xmm12
    vmovsd      %xmm12, 8(%r9)

    vmovsd      16(%rsi), %xmm3            # v
    vmulsd      %xmm9, %xmm3, %xmm12       # rho*v
    vmulsd      %xmm8, %xmm12, %xmm11      # rho*v*r
    vsubsd      %xmm12, %xmm11, %xmm11
    vmulsd      %xmm13, %xmm11, %xmm11
    vmovsd      16(%rdx), %xmm12
    vaddsd      %xmm11, %xmm12, %xmm12
    vmovsd      %xmm12, 16(%r9)

    vmovsd      24(%rsi), %xmm3            # w
    vmulsd      %xmm9, %xmm3, %xmm12       # rho*w
    vmulsd      %xmm8, %xmm12, %xmm11      # rho*w*r
    vsubsd      %xmm12, %xmm11, %xmm11
    vmulsd      %xmm13, %xmm11, %xmm11
    vmovsd      24(%rdx), %xmm12
    vaddsd      %xmm11, %xmm12, %xmm12
    vmovsd      %xmm12, 24(%r9)

    vmovsd      32(%rsi), %xmm9            # p
    vmulsd      %xmm4, %xmm5, %xmm11       # ps*qs
    vmovsd      8(%rsi), %xmm12            # u
    vmulsd      %xmm9, %xmm12, %xmm9       # p*u
    vsubsd      %xmm9, %xmm11, %xmm11      # ps*qs - p*u
    vdivsd      %xmm6, %xmm11, %xmm11      # /(S-qs)
    vmovsd      32(%r11), %xmm12           # E
    vmulsd      %xmm8, %xmm12, %xmm10      # E*r
    vaddsd      %xmm11, %xmm10, %xmm10     # Ustar4
    vsubsd      %xmm12, %xmm10, %xmm10     # Ustar4 - E
    vmulsd      %xmm13, %xmm10, %xmm10
    vmovsd      32(%rdx), %xmm11
    vaddsd      %xmm10, %xmm11, %xmm11
    vmovsd      %xmm11, 32(%r9)
    jmp         .Lnext

    # ---- simple copies of a physical flux ----
.LfluxFL:
    leaq        80(%rsp), %rdx
    jmp         .Lcopy5
.LfluxFR:
    leaq        120(%rsp), %rdx
.Lcopy5:
    vmovupd     (%rdx), %ymm1
    vmovupd     %ymm1, (%r9)
    vmovsd      32(%rdx), %xmm1
    vmovsd      %xmm1, 32(%r9)
    jmp         .Lnext

    # ---- degenerate state: zero flux ----
.Lzero:
    vxorpd      %ymm1, %ymm1, %ymm1
    vmovupd     %ymm1, (%r9)
    vmovsd      %xmm1, 32(%r9)

.Lnext:
    addq        $56, %rax
    addq        $56, %rcx
    addq        $8, %r10
    addq        $40, %r9
    decq        %rdi
    jne         .Lloop

    addq        $224, %rsp
    ret

    .size       spark_riemann, .-spark_riemann
    .section    .note.GNU-stack,"",@progbits
