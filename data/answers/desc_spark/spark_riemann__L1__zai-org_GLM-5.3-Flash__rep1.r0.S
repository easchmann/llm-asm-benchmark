# ---------------------------------------------------------------------------
# spark_riemann - hybrid HLLC/HLLE approximate Riemann solver
#
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# System V AMD64: n=%rdi  qm=%rsi  qp=%rdx  shock=%rcx  hybrid=%r8
#                 tiny=%xmm0  flux=%r9
# GNU as, AT&T syntax. Uses SSE2/AVX/AVX2 only (no AVX-512).
# Per face: L = right face of cell f-1 (qp+56f), R = left face of cell f
# (qm+56f+56).  Registers: %rsi -> qm state, %rdx -> qp state, %rcx -> flux,
# %r8 -> shock, %rdi -> face counter, %rbx -> hybrid.
# ---------------------------------------------------------------------------

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
        .p2align 4

# --- per-state scratch block (offsets from block base pointer) -------------
#   +0  U0=rho   +8  U1=rho*u  +16 U2=rho*v +24 U3=rho*w +32 U4=E
#   +40 u        +48 v         +56 w        +64 p        +72 c
#   +80 F0       +88 F1        +96 F2       +104 F3      +112 F4
# Block L at rsp+0, block R at rsp+120.
# SL@240  SR@248  qs@256  ps@264  tiny@272   (frame = 288 bytes)
# ---------------------------------------------------------------------------
.macro STATE sbase, src
        vmovsd  (\src), %xmm0                # rho
        vmovsd  8(\src), %xmm1               # u
        vmovsd  16(\src), %xmm2              # v
        vmovsd  24(\src), %xmm3              # w
        vmovsd  32(\src), %xmm4              # p
        vmovsd  %xmm0, \sbase(%rsp)          # U0 = rho
        vmovsd  %xmm1, \sbase+40(%rsp)       # u
        vmovsd  %xmm2, \sbase+48(%rsp)       # v
        vmovsd  %xmm3, \sbase+56(%rsp)       # w
        vmovsd  %xmm4, \sbase+64(%rsp)       # p
        # t = u^2 + v^2 + w^2
        vmovsd  %xmm1, %xmm5, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm2, %xmm6, %xmm6
        vmulsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  %xmm3, %xmm6, %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5          # t
        # E = 0.5*rho*t + re
        vmovsd  %xmm0, %xmm7, %xmm7
        vmulsd  .Lhalf(%rip), %xmm7, %xmm7   # 0.5*rho
        vmulsd  %xmm5, %xmm7, %xmm7
        vmovsd  48(\src), %xmm6              # re
        vaddsd  %xmm6, %xmm7, %xmm7          # E
        vmovsd  %xmm7, \sbase+32(%rsp)       # U4 = E
        # c = sqrt(gamma*p/rho)
        vmovsd  40(\src), %xmm6              # gamma
        vmulsd  %xmm4, %xmm6, %xmm6
        vdivsd  %xmm0, %xmm6, %xmm6
        vsqrtsd %xmm6, %xmm6, %xmm6
        vmovsd  %xmm6, \sbase+72(%rsp)       # c
        # U1..U3
        vmovsd  %xmm0, %xmm7, %xmm7
        vmulsd  %xmm1, %xmm7, %xmm7          # rho*u
        vmovsd  %xmm7, \sbase+8(%rsp)        # U1
        vmovsd  %xmm0, %xmm5, %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5          # rho*v
        vmovsd  %xmm5, \sbase+16(%rsp)       # U2
        vmovsd  %xmm0, %xmm6, %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6          # rho*w
        vmovsd  %xmm6, \sbase+24(%rsp)       # U3
        # F0..F4
        vmovsd  %xmm7, \sbase+80(%rsp)       # F0 = rho*u
        vmulsd  %xmm1, %xmm7, %xmm7          # rho*u*u
        vaddsd  %xmm4, %xmm7, %xmm7          # + p
        vmovsd  %xmm7, \sbase+88(%rsp)       # F1
        vmovsd  \sbase+8(%rsp), %xmm5        # rho*u
        vmulsd  %xmm2, %xmm5, %xmm5          # *v
        vmovsd  %xmm5, \sbase+96(%rsp)       # F2
        vmovsd  \sbase+8(%rsp), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6          # *w
        vmovsd  %xmm6, \sbase+104(%rsp)      # F3
        vmovsd  \sbase+32(%rsp), %xmm5       # E
        vaddsd  %xmm4, %xmm5, %xmm5          # E+p
        vmulsd  %xmm1, %xmm5, %xmm5          # *u
        vmovsd  %xmm5, \sbase+112(%rsp)      # F4
.endm

spark_riemann:
        push    %rbx
        mov     %r8, %rbx                    # hybrid
        mov     %rcx, %r8                    # r8 = shock
        mov     %r9, %rcx                    # rcx = flux
        lea     56(%rsi), %rsi               # rsi -> qm state of cell 0
        lea     1(%rdi), %rdi                # face counter = n+1
        sub     $288, %rsp
        vmovsd  %xmm0, 272(%rsp)             # save tiny

.Lface:
        # ---- zero flux if 0 < rho_L,rho_R,p_L,p_R < tiny -------------------
        vmovsd  (%rdx), %xmm1                # rho_L
        vmovsd  32(%rdx), %xmm2              # p_L
        vunpcklpd %xmm2, %xmm1, %xmm1        # [rho_L, p_L]
        vmovsd  (%rsi), %xmm2                # rho_R
        vmovsd  32(%rsi), %xmm3              # p_R
        vunpcklpd %xmm3, %xmm2, %xmm2        # [rho_R, p_R]
        vinsertf128 $1, %xmm2, %ymm1, %ymm1  # [rhoL pL rhoR pR]
        vbroadcastsd 272(%rsp), %ymm2        # tiny
        vcmppd  $1, %ymm2, %ymm1, %ymm3      # val < tiny
        vpxor   %ymm4, %ymm4, %ymm4
        vcmppd  $14, %ymm4, %ymm1, %ymm4     # val > 0
        vandpd  %ymm4, %ymm3, %ymm3
        vmovmskpd %ymm3, %eax
        test    %eax, %eax
        jnz     .Lzero

        # ---- both states ---------------------------------------------------
        STATE   0, %rdx                      # L (qp + 56f)
        STATE   120, %rsi                    # R (qm + 56f + 56)

        # ---- SL = min(uL-cL,uR-cR), SR = max(uL+cL,uR+cR) ------------------
        vmovsd  40(%rsp), %xmm0
        vsubsd  72(%rsp), %xmm0, %xmm0       # uL-cL
        vmovsd  160(%rsp), %xmm1
        vsubsd  192(%rsp), %xmm1, %xmm1      # uR-cR
        vminsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, 240(%rsp)             # SL
        vmovsd  40(%rsp), %xmm2
        vaddsd  72(%rsp), %xmm2, %xmm2       # uL+cL
        vmovsd  160(%rsp), %xmm3
        vaddsd  192(%rsp), %xmm3, %xmm3      # uR+cR
        vmaxsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, 248(%rsp)             # SR

        # ---- HLLE iff hybrid!=0 and (shock[f-1]!=0 or shock[f]!=0) ----------
        test    %rbx, %rbx
        jz      .Lhllc
        cmpq    $0, (%r8)
        jne     .Lhlle
        cmpq    $0, 8(%r8)
        jne     .Lhlle

        # ================= HLLC =============================================
.Lhllc:
        vmovsd  240(%rsp), %xmm0             # SL
        vpxor   %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm0                 # SL >= 0 ?
        jae     .LstoreFL
        # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
        #      / (rhoR*(SR-uR) - rhoL*(SL-uL))
        vmovsd  160(%rsp), %xmm1             # uR
        vmovsd  248(%rsp), %xmm0             # SR
        vsubsd  %xmm1, %xmm0, %xmm0          # SR-uR
        vmovsd  120(%rsp), %xmm2             # rhoR
        vmovsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3          # rhoR*(SR-uR)
        vmulsd  %xmm1, %xmm2, %xmm2          # rhoR*uR
        vmulsd  %xmm0, %xmm2, %xmm2          # numR
        vmovsd  40(%rsp), %xmm4              # uL
        vmovsd  240(%rsp), %xmm5             # SL
        vsubsd  %xmm4, %xmm5, %xmm5          # SL-uL
        vmovsd  (%rsp), %xmm6                # rhoL
        vmovsd  %xmm6, %xmm7, %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7          # rhoL*(SL-uL)
        vmulsd  %xmm4, %xmm6, %xmm6          # rhoL*uL
        vmulsd  %xmm5, %xmm6, %xmm6          # numL
        vsubsd  %xmm7, %xmm3, %xmm3          # denominator
        vsubsd  %xmm6, %xmm2, %xmm2          # numR - numL
        vaddsd  64(%rsp), %xmm2, %xmm2       # + pL
        vsubsd  184(%rsp), %xmm2, %xmm2      # - pR
        vdivsd  %xmm3, %xmm2, %xmm2          # qs
        # ps = rhoL*(SL-uL)*(qs-uL) + pL
        vmovsd  (%rsp), %xmm6                # rhoL
        vmulsd  %xmm5, %xmm6, %xmm6          # rhoL*(SL-uL)
        vmovsd  %xmm2, %xmm7, %xmm7
        vsubsd  %xmm4, %xmm7, %xmm7          # qs-uL
        vmulsd  %xmm7, %xmm6, %xmm6
        vaddsd  64(%rsp), %xmm6, %xmm6       # + pL
        vmovsd  %xmm2, 256(%rsp)             # qs
        vmovsd  %xmm6, 264(%rsp)             # ps
        # pick K / S
        vpxor   %xmm0, %xmm0, %xmm0
        vcomisd %xmm0, %xmm2                 # qs >= 0 ?
        jae     .LK_L
        vmovsd  248(%rsp), %xmm7             # SR
        vcomisd %xmm0, %xmm7                 # SR >= 0 ?
        jae     .LK_R
        jmp     .LstoreFR                    # F = F_R

.LK_L:
        mov     %rsp, %r11                   # U_L block
        lea     80(%rsp), %r10               # F_L block
        vmovsd  240(%rsp), %xmm0             # S = SL
        jmp     .LhllcK
.LK_R:
        lea     120(%rsp), %r11              # U_R block
        lea     200(%rsp), %r10              # F_R block
        vmovsd  248(%rsp), %xmm0             # S = SR

.LhllcK:
        # d = S - qs ;  S-uK ;  alpha = rhoK*(S-uK)/d
        vmovsd  %xmm0, %xmm1, %xmm1
        vsubsd  256(%rsp), %xmm1, %xmm1      # d
        vmovsd  %xmm0, %xmm2, %xmm2
        vsubsd  40(%r11), %xmm2, %xmm2       # S-uK
        vmovsd  (%r11), %xmm3                # rhoK
        vmulsd  %xmm2, %xmm3, %xmm3
        vdivsd  %xmm1, %xmm3, %xmm3          # alpha
        # F = F_K + S*(Us - U_K)
        vmovsd  %xmm3, %xmm5, %xmm5          # Us0 = alpha
        vsubsd  (%r11), %xmm5, %xmm5         # - U0
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  (%r10), %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx)
        vmovsd  %xmm3, %xmm5, %xmm5
        vmulsd  256(%rsp), %xmm5, %xmm5      # Us1 = alpha*qs
        vsubsd  8(%r11), %xmm5, %xmm5        # - U1
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  8(%r10), %xmm5, %xmm5
        vmovsd  %xmm5, 8(%rcx)
        vmovsd  (%r11), %xmm5                # rhoK
        vmulsd  48(%r11), %xmm5, %xmm5       # *vK
        vmulsd  %xmm2, %xmm5, %xmm5          # *(S-uK)
        vdivsd  %xmm1, %xmm5, %xmm5          # /d
        vsubsd  16(%r11), %xmm5, %xmm5       # - U2
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  16(%r10), %xmm5, %xmm5
        vmovsd  %xmm5, 16(%rcx)
        vmovsd  (%r11), %xmm5
        vmulsd  56(%r11), %xmm5, %xmm5       # *wK
        vmulsd  %xmm2, %xmm5, %xmm5
        vdivsd  %xmm1, %xmm5, %xmm5
        vsubsd  24(%r11), %xmm5, %xmm5       # - U3
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  24(%r10), %xmm5, %xmm5
        vmovsd  %xmm5, 24(%rcx)
        vmovsd  32(%r11), %xmm5              # EK
        vmulsd  %xmm2, %xmm5, %xmm5          # E*(S-uK)
        vdivsd  %xmm1, %xmm5, %xmm5          # /d
        vmovsd  264(%rsp), %xmm6             # ps
        vmulsd  256(%rsp), %xmm6, %xmm6      # ps*qs
        vmovsd  64(%r11), %xmm7              # pK
        vmulsd  40(%r11), %xmm7, %xmm7       # pK*uK
        vsubsd  %xmm7, %xmm6, %xmm6
        vdivsd  %xmm1, %xmm6, %xmm6          # /d
        vaddsd  %xmm6, %xmm5, %xmm5          # Us4
        vsubsd  32(%r11), %xmm5, %xmm5       # - U4
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  32(%r10), %xmm5, %xmm5       # + F4
        vmovsd  %xmm5, 32(%rcx)
        jmp     .Ladvance

        # ================= HLLE =============================================
.Lhlle:
        vpxor   %xmm0, %xmm0, %xmm0
        vmovsd  240(%rsp), %xmm1             # SL
        vcomisd %xmm0, %xmm1
        ja      .LstoreFL                    # SL > 0 -> F_L
        vmovsd  248(%rsp), %xmm1             # SR
        vcomisd %xmm0, %xmm1
        jb      .LstoreFR                    # SR < 0 -> F_R
        # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
        vbroadcastsd 240(%rsp), %ymm4        # SL
        vbroadcastsd 248(%rsp), %ymm5        # SR
        vmulpd  %ymm4, %ymm5, %ymm6          # SR*SL
        vmovupd 80(%rsp), %ymm0              # F_L
        vmulpd  %ymm5, %ymm0, %ymm0          # SR*F_L
        vmovupd 200(%rsp), %ymm1             # F_R
        vmulpd  %ymm4, %ymm1, %ymm1          # SL*F_R
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd 120(%rsp), %ymm2             # U_R
        vsubpd  (%rsp), %ymm2, %ymm2         # U_R - U_L
        vmulpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovsd  248(%rsp), %xmm7
        vsubsd  240(%rsp), %xmm7, %xmm7      # SR - SL
        vbroadcastsd %xmm7, %ymm2
        vdivpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)                # flux[0..3]
        # component 4
        vmovsd  248(%rsp), %xmm1             # SR (xmm1 was clobbered by vmulpd)
        vmovsd  112(%rsp), %xmm0             # F_L4
        vmulsd  %xmm1, %xmm0, %xmm0          # SR*F_L4
        vmovsd  232(%rsp), %xmm2             # F_R4
        vmulsd  240(%rsp), %xmm2, %xmm2      # SL*F_R4
        vsubsd  %xmm2, %xmm0, %xmm0
        vmovsd  152(%rsp), %xmm2             # U_R4
        vmovsd  32(%rsp), %xmm3              # U_L4
        vsubsd  %xmm3, %xmm2, %xmm2          # U_R4 - U_L4
        vmovsd  %xmm1, %xmm3, %xmm3          # SR
        vmulsd  240(%rsp), %xmm3, %xmm3      # SR*SL
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm7, %xmm0, %xmm0          # /(SR-SL)
        vmovsd  %xmm0, 32(%rcx)              # flux[4]
        jmp     .Ladvance

        # ================= store helpers ====================================
.LstoreFL:
        vmovupd 80(%rsp), %ymm0
        vmovupd %ymm0, (%rcx)
        vmovsd  112(%rsp), %xmm1
        vmovsd  %xmm1, 32(%rcx)
        jmp     .Ladvance
.LstoreFR:
        vmovupd 200(%rsp), %ymm0
        vmovupd %ymm0, (%rcx)
        vmovsd  232(%rsp), %xmm1
        vmovsd  %xmm1, 32(%rcx)
        jmp     .Ladvance
.Lzero:
        vpxor   %xmm0, %xmm0, %xmm0
        vmovupd %ymm0, (%rcx)
        vmovsd  %xmm0, 32(%rcx)
        jmp     .Ladvance

        # ================= loop bookkeeping =================================
.Ladvance:
        add     $56, %rsi
        add     $56, %rdx
        add     $40, %rcx
        add     $8, %r8
        dec     %rdi
        jnz     .Lface
        add     $288, %rsp
        pop     %rbx
        vzeroupper
        ret

        .size spark_riemann, .-spark_riemann

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
