    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
# rdi=n, rsi=q, rdx=shock, rcx=hybrid,
# xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8... wait flux is 9th arg
# Integer args: n(rdi), q(rsi), shock(rdx), hybrid(rcx), flux(r8)  <- 5th integer arg
# FP args: tiny(xmm0), smalldens(xmm1), smallpres(xmm2), cvisc(xmm3)

# Stack frame layout (rbp-relative):
#   -8    : n
#   -16   : q base pointer (points to cell -3)
#   -24   : shock pointer (points to shock[0] i.e. cell -1)
#   -32   : hybrid
#   -40   : flux
#   -48   : tiny
#   -56   : smalldens
#   -64   : smallpres
#   -72   : cvisc
#   -80   : f (face index)
#   -88   : fA (flatten factor of cell A)  (not needed persistently)
#   -96   : scratch
#  -160   : VL[7]  (56 bytes)  -> -160 .. -105
#  -224   : VR[7]
#  -288   : FL[5]
#  -352   : FR[5]
#  -416   : UL[5]
#  -480   : UR[5]
#  -544   : USL[5]
#  -608   : USR[5]
#  -672   : FRES[5]
#  -736   : misc

    .set   OFF_N,      -8
    .set   OFF_Q,      -16
    .set   OFF_SHOCK,  -24
    .set   OFF_HYB,    -32
    .set   OFF_FLUX,   -40
    .set   OFF_TINY,   -48
    .set   OFF_SDENS,  -56
    .set   OFF_SPRES,  -64
    .set   OFF_CVISC,  -72
    .set   OFF_F,      -80
    .set   OFF_CELL,   -88
    .set   OFF_SCR,    -96
    .set   OFF_VL,     -160
    .set   OFF_VR,     -224
    .set   OFF_FL,     -288
    .set   OFF_FR,     -352
    .set   OFF_UL,     -416
    .set   OFF_UR,     -480
    .set   OFF_USL,    -544
    .set   OFF_USR,    -608
    .set   OFF_RES,    -672
    .set   OFF_SAVE,   -736
    .set   FRAMESZ,    800

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $FRAMESZ, %rsp
    andq    $-32, %rsp          # align (rbp still valid for offsets)

    movq    %rdi, OFF_N(%rbp)
    movq    %rsi, OFF_Q(%rbp)
    movq    %rdx, OFF_SHOCK(%rbp)
    movq    %rcx, OFF_HYB(%rbp)
    movq    %r8,  OFF_FLUX(%rbp)
    vmovsd  %xmm0, OFF_TINY(%rbp)
    vmovsd  %xmm1, OFF_SDENS(%rbp)
    vmovsd  %xmm2, OFF_SPRES(%rbp)
    vmovsd  %xmm3, OFF_CVISC(%rbp)

    # q base: pointer to cell 0 -> q + 3*7*8 = q + 168
    # we will address cell i as qbase + i*56 where qbase = q + 168
    addq    $168, %rsi
    movq    %rsi, OFF_Q(%rbp)
    # shock: shock[i+1] for cell i -> sbase + i*8 where sbase = shock + 8
    addq    $8, %rdx
    movq    %rdx, OFF_SHOCK(%rbp)

    movq    $0, OFF_F(%rbp)

#==========================================================
# main loop over faces f = 0 .. n
#==========================================================
.Lface_loop:
    movq    OFF_F(%rbp), %rbx          # f

    #----- compute VL = Q+ of cell A = f-1 -----
    movq    %rbx, %rax
    decq    %rax                       # cell index A
    movq    %rax, OFF_CELL(%rbp)
    leaq    OFF_VL(%rbp), %r15
    movl    $1, %r14d                  # plus direction
    call    .Lreconstruct

    #----- compute VR = Q- of cell B = f -----
    movq    %rbx, %rax
    movq    %rax, OFF_CELL(%rbp)
    leaq    OFF_VR(%rbp), %r15
    xorl    %r14d, %r14d               # minus direction
    call    .Lreconstruct

    #----- floor density and pressure -----
    vmovsd  OFF_SDENS(%rbp), %xmm7
    vmovsd  OFF_SPRES(%rbp), %xmm8
    vmovsd  OFF_VL+0(%rbp), %xmm0
    vmaxsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_VL+0(%rbp)
    vmovsd  OFF_VL+32(%rbp), %xmm0
    vmaxsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_VL+32(%rbp)
    vmovsd  OFF_VR+0(%rbp), %xmm0
    vmaxsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_VR+0(%rbp)
    vmovsd  OFF_VR+32(%rbp), %xmm0
    vmaxsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_VR+32(%rbp)

    #----- Riemann solve -----
    # check zero-flux condition:
    # if (0 < rho_s < tau) or (0 < p_s < tau) for either side -> F^R = 0
    vmovsd  OFF_TINY(%rbp), %xmm9
    xorl    %r12d, %r12d               # flag: 1 -> zero flux

    vmovsd  OFF_VL+0(%rbp), %xmm0
    call    .Lchk
    vmovsd  OFF_VL+32(%rbp), %xmm0
    call    .Lchk
    vmovsd  OFF_VR+0(%rbp), %xmm0
    call    .Lchk
    vmovsd  OFF_VR+32(%rbp), %xmm0
    call    .Lchk

    testq   %r12, %r12
    jz      .Lriemann

    # zero flux
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_RES+0(%rbp)
    vmovsd  %xmm0, OFF_RES+8(%rbp)
    vmovsd  %xmm0, OFF_RES+16(%rbp)
    vmovsd  %xmm0, OFF_RES+24(%rbp)
    vmovsd  %xmm0, OFF_RES+32(%rbp)
    jmp     .Lvisc

.Lriemann:
    # ---- left side quantities ----
    # c_L
    vmovsd  OFF_VL+40(%rbp), %xmm0     # gamma_L
    vmulsd  OFF_VL+32(%rbp), %xmm0, %xmm0  # gamma*p
    vdivsd  OFF_VL+0(%rbp), %xmm0, %xmm0   # /rho
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_SCR+0(%rbp)     # cL
    vmovsd  OFF_VR+40(%rbp), %xmm1
    vmulsd  OFF_VR+32(%rbp), %xmm1, %xmm1
    vdivsd  OFF_VR+0(%rbp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, OFF_SCR+8(%rbp)     # cR

    # S_L = min(uL-cL, uR-cR) ; S_R = max(uL+cL, uR+cR)
    vmovsd  OFF_VL+8(%rbp), %xmm2       # uL
    vmovsd  OFF_VR+8(%rbp), %xmm3       # uR
    vsubsd  %xmm0, %xmm2, %xmm4         # uL-cL
    vsubsd  %xmm1, %xmm3, %xmm5         # uR-cR
    vminsd  %xmm5, %xmm4, %xmm4         # SL
    vaddsd  %xmm0, %xmm2, %xmm6
    vaddsd  %xmm1, %xmm3, %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6         # SR
    vmovsd  %xmm4, OFF_SCR+16(%rbp)     # SL
    vmovsd  %xmm6, OFF_SCR+24(%rbp)     # SR

    # E_L, E_R
    leaq    OFF_VL(%rbp), %rsi
    call    .Lenergy                   # -> xmm0
    vmovsd  %xmm0, OFF_SCR+32(%rbp)    # EL
    leaq    OFF_VR(%rbp), %rsi
    call    .Lenergy
    vmovsd  %xmm0, OFF_SCR+40(%rbp)    # ER

    # U_L = (rho, rho*u, EL)  -> store as 5-vector (rho, rho*u, rho*v, rho*w, E)
    # spec: U_s = (rho_s, rho_s u_s, E_s) meaning momentum vector all 3 comps
    leaq    OFF_VL(%rbp), %rsi
    leaq    OFF_UL(%rbp), %rdi
    vmovsd  OFF_SCR+32(%rbp), %xmm0
    call    .Lmakeu
    leaq    OFF_VR(%rbp), %rsi
    leaq    OFF_UR(%rbp), %rdi
    vmovsd  OFF_SCR+40(%rbp), %xmm0
    call    .Lmakeu

    # F_L, F_R
    leaq    OFF_VL(%rbp), %rsi
    leaq    OFF_FL(%rbp), %rdi
    vmovsd  OFF_SCR+32(%rbp), %xmm0
    call    .Lmakef
    leaq    OFF_VR(%rbp), %rsi
    leaq    OFF_FR(%rbp), %rdi
    vmovsd  OFF_SCR+40(%rbp), %xmm0
    call    .Lmakef

    # q* = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR)
    #      / (rhoR (SR-uR) - rhoL (SL-uL))
    vmovsd  OFF_SCR+16(%rbp), %xmm4     # SL
    vmovsd  OFF_SCR+24(%rbp), %xmm6     # SR
    vmovsd  OFF_VL+0(%rbp), %xmm8       # rhoL
    vmovsd  OFF_VR+0(%rbp), %xmm9       # rhoR
    vmovsd  OFF_VL+8(%rbp), %xmm10      # uL
    vmovsd  OFF_VR+8(%rbp), %xmm11      # uR
    vsubsd  %xmm10, %xmm4, %xmm12       # NL = SL-uL
    vsubsd  %xmm11, %xmm6, %xmm13       # NR = SR-uR
    vmovsd  %xmm12, OFF_SCR+48(%rbp)    # NL
    vmovsd  %xmm13, OFF_SCR+56(%rbp)    # NR
    vmulsd  %xmm9, %xmm13, %xmm0        # rhoR*NR
    vmulsd  %xmm8, %xmm12, %xmm1        # rhoL*NL
    vsubsd  %xmm1, %xmm0, %xmm2         # denom
    vmulsd  %xmm11, %xmm0, %xmm3        # rhoR*NR*uR
    vmulsd  %xmm10, %xmm1, %xmm5        # rhoL*NL*uL
    vsubsd  %xmm5, %xmm3, %xmm3
    vaddsd  OFF_VL+32(%rbp), %xmm3, %xmm3
    vsubsd  OFF_VR+32(%rbp), %xmm3, %xmm3
    vdivsd  %xmm2, %xmm3, %xmm3         # qstar
    vmovsd  %xmm3, OFF_SCR+64(%rbp)     # qstar

    # p* = rhoL*NL*(qstar-uL) + pL
    vsubsd  %xmm10, %xmm3, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  OFF_VL+32(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, OFF_SCR+72(%rbp)     # pstar

    # U*_L
    leaq    OFF_VL(%rbp), %rsi
    leaq    OFF_USL(%rbp), %rdi
    vmovsd  OFF_SCR+32(%rbp), %xmm0     # EL
    vmovsd  OFF_SCR+48(%rbp), %xmm1     # NL
    vmovsd  OFF_SCR+16(%rbp), %xmm2     # SL
    call    .Lmakeustar
    # U*_R
    leaq    OFF_VR(%rbp), %rsi
    leaq    OFF_USR(%rbp), %rdi
    vmovsd  OFF_SCR+40(%rbp), %xmm0     # ER
    vmovsd  OFF_SCR+56(%rbp), %xmm1     # NR
    vmovsd  OFF_SCR+24(%rbp), %xmm2     # SR
    call    .Lmakeustar

    #----- choose flux -----
    # H = shock[A] != 0 || shock[B] != 0
    movq    OFF_HYB(%rbp), %rax
    testq   %rax, %rax
    jz      .Lhllc
    movq    OFF_SHOCK(%rbp), %rax
    movq    OFF_F(%rbp), %rbx
    movq    -8(%rax,%rbx,8), %rcx       # shock cell f-1
    orq     (%rax,%rbx,8), %rcx         # shock cell f
    testq   %rcx, %rcx
    jz      .Lhllc
    jmp     .Lhll

.Lhllc:
    # F^R = FL            if SL >= 0
    #     = FL + SL*(USL - UL)  if SL<0 && qstar>=0
    #     = FR + SR*(USR - UR)  if SL<0 && qstar<0 && SR>=0
    #     = FR            otherwise
    vxorpd  %xmm15, %xmm15, %xmm15
    vmovsd  OFF_SCR+16(%rbp), %xmm4     # SL
    vcomisd %xmm15, %xmm4
    jb      .Lhllc_1
    # SL >= 0 -> FL
    leaq    OFF_FL(%rbp), %rsi
    call    .Lcopy5
    jmp     .Lvisc
.Lhllc_1:
    vmovsd  OFF_SCR+64(%rbp), %xmm3     # qstar
    vcomisd %xmm15, %xmm3
    jb      .Lhllc_2
    # FL + SL*(USL-UL)
    leaq    OFF_FL(%rbp), %rsi
    leaq    OFF_USL(%rbp), %rdi
    leaq    OFF_UL(%rbp), %rcx
    vmovsd  OFF_SCR+16(%rbp), %xmm0
    call    .Lcombine
    jmp     .Lvisc
.Lhllc_2:
    vmovsd  OFF_SCR+24(%rbp), %xmm6     # SR
    vcomisd %xmm15, %xmm6
    jb      .Lhllc_3
    leaq    OFF_FR(%rbp), %rsi
    leaq    OFF_USR(%rbp), %rdi
    leaq    OFF_UR(%rbp), %rcx
    vmovsd  OFF_SCR+24(%rbp), %xmm0
    call    .Lcombine
    jmp     .Lvisc
.Lhllc_3:
    leaq    OFF_FR(%rbp), %rsi
    call    .Lcopy5
    jmp     .Lvisc

.Lhll:
    # F = FL if SL > 0 ; FR if SL<=0 && SR<0 ;
    #     (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    vxorpd  %xmm15, %xmm15, %xmm15
    vmovsd  OFF_SCR+16(%rbp), %xmm4     # SL
    vcomisd %xmm15, %xmm4
    jbe     .Lhll_1
    leaq    OFF_FL(%rbp), %rsi
    call    .Lcopy5
    jmp     .Lvisc
.Lhll_1:
    vmovsd  OFF_SCR+24(%rbp), %xmm6     # SR
    vcomisd %xmm15, %xmm6
    jae     .Lhll_2
    leaq    OFF_FR(%rbp), %rsi
    call    .Lcopy5
    jmp     .Lvisc
.Lhll_2:
    vmovsd  OFF_SCR+16(%rbp), %xmm4
    vmovsd  OFF_SCR+24(%rbp), %xmm6
    vsubsd  %xmm4, %xmm6, %xmm7         # SR-SL
    vmulsd  %xmm4, %xmm6, %xmm8         # SR*SL
    xorl    %eax, %eax
.Lhll_loop:
    vmovsd  OFF_FL(%rbp,%rax,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0         # SR*FL
    vmovsd  OFF_FR(%rbp,%rax,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1         # SL*FR
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  OFF_UR(%rbp,%rax,8), %xmm2
    vsubsd  OFF_UL(%rbp,%rax,8), %xmm2, %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_RES(%rbp,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lhll_loop
    jmp     .Lvisc

#----------------------------------------------------------
.Lvisc:
    # nu = cvisc * max(uA - uB, 0) using unreconstructed cells
    movq    OFF_Q(%rbp), %rsi
    movq    OFF_F(%rbp), %rbx
    # cell A = f-1 : offset (f-1)*56 ; cell B = f : offset f*56
    movq    %rbx, %rax
    imulq   $56, %rax, %rax
    leaq    (%rsi,%rax), %r9            # cell B base
    leaq    -56(%r9), %r8               # cell A base

    vmovsd  8(%r8), %xmm0
    vsubsd  8(%r9), %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmulsd  OFF_CVISC(%rbp), %xmm0, %xmm14   # nu

    # W_C = (rho, rho*u, rho*v, rho*w, E)
    # F += nu*(W_A - W_B)
    # mass
    vmovsd  0(%r8), %xmm2
    vsubsd  0(%r9), %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  OFF_RES+0(%rbp), %xmm2, %xmm2
    vmovsd  %xmm2, OFF_RES+0(%rbp)
    # momentum x,y,z
    vmovsd  0(%r8), %xmm3               # rhoA
    vmovsd  0(%r9), %xmm4               # rhoB
    xorl    %eax, %eax
.Lvisc_mom:
    vmovsd  8(%r8,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  8(%r9,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vaddsd  OFF_RES+8(%rbp,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, OFF_RES+8(%rbp,%rax,8)
    incq    %rax
    cmpq    $3, %rax
    jb      .Lvisc_mom
    # energy
    movq    %r8, %rsi
    movq    %r9, %r13
    call    .Lenergy                    # E_A in xmm0
    vmovsd  %xmm0, OFF_SCR+80(%rbp)
    movq    %r13, %rsi
    call    .Lenergy                    # E_B
    vmovsd  OFF_SCR+80(%rbp), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  OFF_RES+32(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, OFF_RES+32(%rbp)

    # store to flux
    movq    OFF_FLUX(%rbp), %rdi
    movq    OFF_F(%rbp), %rbx
    leaq    (%rbx,%rbx,4), %rax         # f*5
    leaq    (%rdi,%rax,8), %rdi
    vmovsd  OFF_RES+0(%rbp), %xmm0
    vmovsd  %xmm0, 0(%rdi)
    vmovsd  OFF_RES+8(%rbp), %xmm0
    vmovsd  %xmm0, 8(%rdi)
    vmovsd  OFF_RES+16(%rbp), %xmm0
    vmovsd  %xmm0, 16(%rdi)
    vmovsd  OFF_RES+24(%rbp), %xmm0
    vmovsd  %xmm0, 24(%rdi)
    vmovsd  OFF_RES+32(%rbp), %xmm0
    vmovsd  %xmm0, 32(%rdi)

    # advance
    movq    OFF_F(%rbp), %rbx
    incq    %rbx
    movq    %rbx, OFF_F(%rbp)
    cmpq    OFF_N(%rbp), %rbx
    jle     .Lface_loop

    # epilogue
    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

#==========================================================
# .Lchk : if (0 < x < tau) set r12=1 ; x in xmm0, tau in xmm9
#==========================================================
.Lchk:
    vxorpd  %xmm10, %xmm10, %xmm10
    vcomisd %xmm10, %xmm0
    jbe     .Lchk_done                  # x <= 0 (or nan)
    vcomisd %xmm0, %xmm9                # tau > x ?
    jbe     .Lchk_done
    movl    $1, %r12d
.Lchk_done:
    ret

#==========================================================
# .Lenergy : E = 0.5*rho*(u^2+v^2+w^2) + eps
#   rsi -> state (7 doubles), result xmm0
#   clobbers xmm0,xmm1,xmm2
#==========================================================
.Lenergy:
    vmovsd  8(%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  16(%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  24(%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  0(%rsi), %xmm0, %xmm0
    vmovsd  .LC_half(%rip), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  48(%rsi), %xmm0, %xmm0
    ret

#==========================================================
# .Lmakeu : U = (rho, rho*u, rho*v, rho*w, E)
#   rsi -> state, rdi -> dest, xmm0 = E
#==========================================================
.Lmakeu:
    vmovsd  0(%rsi), %xmm1              # rho
    vmovsd  %xmm1, 0(%rdi)
    vmovsd  8(%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 8(%rdi)
    vmovsd  16(%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%rdi)
    vmovsd  24(%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 24(%rdi)
    vmovsd  %xmm0, 32(%rdi)
    ret

#==========================================================
# .Lmakef : F = (rho*u, rho*u*u + p, rho*u*v, rho*u*w, (E+p)*u)
#   rsi -> state, rdi -> dest, xmm0 = E
#==========================================================
.Lmakef:
    vmovsd  0(%rsi), %xmm1              # rho
    vmovsd  8(%rsi), %xmm2              # u
    vmovsd  32(%rsi), %xmm3             # p
    vmulsd  %xmm1, %xmm2, %xmm4         # rho*u
    vmovsd  %xmm4, 0(%rdi)
    vmulsd  %xmm2, %xmm4, %xmm5         # rho*u*u
    vaddsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, 8(%rdi)
    vmovsd  16(%rsi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, 16(%rdi)
    vmovsd  24(%rsi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, 24(%rdi)
    vaddsd  %xmm3, %xmm0, %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  %xmm5, 32(%rdi)
    ret

#==========================================================
# .Lmakeustar :
#   U* = (rho*N/D, (rho*N/D)*q*, rho*v*N/D, rho*w*N/D,
#         (E*N + p* q* - p u)/D)
#   rsi -> state, rdi -> dest, xmm0 = E, xmm1 = N, xmm2 = S
#   qstar at OFF_SCR+64, pstar at OFF_SCR+72
#==========================================================
.Lmakeustar:
    vmovsd  OFF_SCR+64(%rbp), %xmm3     # qstar
    vsubsd  %xmm3, %xmm2, %xmm4         # D = S - qstar
    vmovsd  0(%rsi), %xmm5              # rho
    vmulsd  %xmm1, %xmm5, %xmm6          # rho*N
    vdivsd  %xmm4, %xmm6, %xmm6          # rho*N/D
    vmovsd  %xmm6, 0(%rdi)
    vmulsd  %xmm3, %xmm6, %xmm7
    vmovsd  %xmm7, 8(%rdi)
    vmovsd  16(%rsi), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, 16(%rdi)
    vmovsd  24(%rsi), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, 24(%rdi)
    vmulsd  %xmm1, %xmm0, %xmm7          # E*N
    vmovsd  OFF_SCR+72(%rbp), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8          # p* q*
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  32(%rsi), %xmm8              # p
    vmulsd  8(%rsi), %xmm8, %xmm8        # p*u
    vsubsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, 32(%rdi)
    ret

#==========================================================
# .Lcopy5 : RES = [rsi] (5 doubles)
#==========================================================
.Lcopy5:
    vmovsd  0(%rsi), %xmm0
    vmovsd  %xmm0, OFF_RES+0(%rbp)
    vmovsd  8(%rsi), %xmm0
    vmovsd  %xmm0, OFF_RES+8(%rbp)
    vmovsd  16(%rsi), %xmm0
    vmovsd  %xmm0, OFF_RES+16(%rbp)
    vmovsd  24(%rsi), %xmm0
    vmovsd  %xmm0, OFF_RES+24(%rbp)
    vmovsd  32(%rsi), %xmm0
    vmovsd  %xmm0, OFF_RES+32(%rbp)
    ret

#==========================================================
# .Lcombine : RES = [rsi] + xmm0*([rdi] - [rcx])
#==========================================================
.Lcombine:
    xorl    %eax, %eax
.Lcomb_loop:
    vmovsd  (%rdi,%rax,8), %xmm1
    vsubsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rsi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, OFF_RES(%rbp,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lcomb_loop
    ret

#==========================================================
# .Lreconstruct
#  Input: OFF_CELL(%rbp) = cell index C, %r15 = dest (7 doubles),
#         %r14 = 1 for plus (Q+), 0 for minus (Q-)
#  Computes flattening factor f_C and the WENO reconstruction.
#  Clobbers: rax,rcx,rdx,rsi,rdi,r8,r9,r10,r11, xmm*
#  Preserves: rbx, r12, r13, r14, r15
#==========================================================
.Lreconstruct:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # base pointer of cell C
    movq    OFF_Q(%rbp), %rsi
    movq    OFF_CELL(%rbp), %rax
    imulq   $56, %rax, %rax
    addq    %rax, %rsi                  # rsi -> cell C
    movq    %rsi, %r13                  # keep

    #---------------- flattening ----------------
    # Delta p = |p_{C+1} - p_{C-1}|
    vmovsd  32+56(%rsi), %xmm0
    vsubsd  32-56(%rsi), %xmm0, %xmm0
    vandpd  .LC_absmask(%rip), %xmm0, %xmm0     # dp
    # den = max(eta, |p_{C+2}-p_{C-2}|)
    vmovsd  32+112(%rsi), %xmm1
    vsubsd  32-112(%rsi), %xmm1, %xmm1
    vandpd  .LC_absmask(%rip), %xmm1, %xmm1
    vmovsd  .LC_eta(%rip), %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm3                 # b
    # Z = dp / (gamma_C * p_C)
    vmovsd  40(%rsi), %xmm4
    vmulsd  32(%rsi), %xmm4, %xmm4
    vdivsd  %xmm4, %xmm0, %xmm5                 # Z
    # a = max(0, min(1, (0.85-b)/0.10))
    vmovsd  .LC_p85(%rip), %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vmulsd  .LC_inv010(%rip), %xmm6, %xmm6
    vmovsd  .LC_one(%rip), %xmm7
    vminsd  %xmm7, %xmm6, %xmm6
    vxorpd  %xmm8, %xmm8, %xmm8
    vmaxsd  %xmm8, %xmm6, %xmm6                 # a
    # if u_{C+1} < u_C : f = max(a, min(1,(0.75-Z)/0.5)) else f = 1
    vmovsd  8+56(%rsi), %xmm9
    vmovsd  8(%rsi), %xmm10
    vcomisd %xmm9, %xmm10                       # u_C > u_{C+1} ?
    jbe     .Lflat_one
    vmovsd  .LC_p75(%rip), %xmm11
    vsubsd  %xmm5, %xmm11, %xmm11
    vmulsd  .LC_inv050(%rip), %xmm11, %xmm11
    vminsd  %xmm7, %xmm11, %xmm11
    vmaxsd  %xmm6, %xmm11, %xmm11
    vmovsd  %xmm11, OFF_SAVE+0(%rbp)            # fC
    jmp     .Lflat_done
.Lflat_one:
    vmovsd  .LC_one(%rip), %xmm11
    vmovsd  %xmm11, OFF_SAVE+0(%rbp)
.Lflat_done:

    #---------------- WENO over 7 variables ----------------
    xorl    %r12d, %r12d                        # variable index v
.Lvar_loop:
    # load q_{-2..2} for variable v:  base rsi = cell C, stride 56
    movq    %r13, %rsi
    leaq    (%rsi,%r12,8), %rdi                 # &q_0
    vmovsd  -112(%rdi), %xmm0                   # qm2
    vmovsd  -56(%rdi), %xmm1                    # qm1
    vmovsd  0(%rdi), %xmm2                      # q0
    vmovsd  56(%rdi), %xmm3                     # qp1
    vmovsd  112(%rdi), %xmm4                    # qp2

    # ---- smoothness indicators ----
    # beta1 = 13/12 (qm2 - 2 qm1 + q0)^2 + 1/4 (qm2 - 4 qm1 + 3 q0)^2
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5                 # qm2-2qm1+q0
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmovsd  .LC_four(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vmovsd  .LC_three(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5                 # beta1
    vmovsd  %xmm5, OFF_SAVE+8(%rbp)

    # beta2 = 13/12 (qm1 - 2 q0 + qp1)^2 + 1/4 (qm1 - qp1)^2
    vaddsd  %xmm2, %xmm2, %xmm6
    vsubsd  %xmm6, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6                 # beta2
    vmovsd  %xmm6, OFF_SAVE+16(%rbp)

    # beta3 = 13/12 (q0 - 2 qp1 + qp2)^2 + 1/4 (3 q0 - 4 qp1 + qp2)^2
    vaddsd  %xmm3, %xmm3, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_13_12(%rip), %xmm7, %xmm7
    vmovsd  .LC_three(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  .LC_four(%rip), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC_quarter(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7                 # beta3
    vmovsd  %xmm7, OFF_SAVE+24(%rbp)

    # tau5 = |beta1 - beta3|
    vsubsd  %xmm7, %xmm5, %xmm8
    vandpd  .LC_absmask(%rip), %xmm8, %xmm8
    vmovsd  %xmm8, OFF_SAVE+32(%rbp)            # tau5

    # weights: r_k = 1 + tau5/(beta_k + 1e-36)
    vmovsd  .LC_eps36(%rip), %xmm9
    vmovsd  .LC_one(%rip), %xmm10
    vaddsd  %xmm9, %xmm5, %xmm11
    vdivsd  %xmm11, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11              # r1
    vaddsd  %xmm9, %xmm6, %xmm12
    vdivsd  %xmm12, %xmm8, %xmm12
    vaddsd  %xmm10, %xmm12, %xmm12              # r2
    vaddsd  %xmm9, %xmm7, %xmm13
    vdivsd  %xmm13, %xmm8, %xmm13
    vaddsd  %xmm10, %xmm13, %xmm13              # r3

    # choose gamma weights by direction
    testl   %r14d, %r14d
    jz      .Lminus_g
    # plus: g = (0.1, 0.6, 0.3)
    vmovsd  .LC_p1(%rip), %xmm14
    vmovsd  .LC_p6(%rip), %xmm15
    vmovsd  .LC_p3(%rip), %xmm9
    jmp     .Lg_done
.Lminus_g:
    vmovsd  .LC_p3(%rip), %xmm14
    vmovsd  .LC_p6(%rip), %xmm15
    vmovsd  .LC_p1(%rip), %xmm9
.Lg_done:
    vmulsd  %xmm14, %xmm11, %xmm11              # alpha1
    vmulsd  %xmm15, %xmm12, %xmm12              # alpha2
    vmulsd  %xmm9,  %xmm13, %xmm13              # alpha3
    vaddsd  %xmm12, %xmm11, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14              # sum
    vdivsd  %xmm14, %xmm11, %xmm11              # w1
    vdivsd  %xmm14, %xmm12, %xmm12              # w2
    vdivsd  %xmm14, %xmm13, %xmm13              # w3

    # polynomials
    testl   %r14d, %r14d
    jz      .Lpoly_minus
    # P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0
    vmovsd  .LC_1_3(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .LC_7_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC_11_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5                 # P1
    # P2 = -1/6 qm1 + 5/6 q0 + 1/3 qp1
    vmovsd  .LC_1_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  .LC_5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmovsd  .LC_1_3(%rip), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm6                 # P2
    # P3 = 1/3 q0 + 5/6 qp1 - 1/6 qp2
    vmovsd  .LC_1_3(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vmovsd  .LC_5_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  .LC_1_6(%rip), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7                 # P3
    jmp     .Lpoly_done
.Lpoly_minus:
    # M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0
    vmovsd  .LC_1_6(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .LC_5_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  .LC_1_3(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm5                 # M1
    # M2 = 1/3 qm1 + 5/6 q0 - 1/6 qp1
    vmovsd  .LC_1_3(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  .LC_5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC_1_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6                 # M2
    # M3 = 11/6 q0 - 7/6 qp1 + 1/3 qp2
    vmovsd  .LC_11_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vmovsd  .LC_7_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmovsd  .LC_1_3(%rip), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7                 # M3
.Lpoly_done:
    # qrec = w1*P1 + w2*P2 + w3*P3
    vmulsd  %xmm11, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5                 # weno value

    # apply flattening: f*qrec + (1-f)*q0
    vmovsd  OFF_SAVE+0(%rbp), %xmm8             # f
    vmulsd  %xmm8, %xmm5, %xmm5
    vmovsd  .LC_one(%rip), %xmm9
    vsubsd  %xmm8, %xmm9, %xmm9
    vmulsd  %xmm2, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm5, %xmm5

    vmovsd  %xmm5, (%r15,%r12,8)
    # keep q0 for monotonicity check later: stored in dest-complement
    # We need both q+ and q- for the check. Handle below.

    incq    %r12
    cmpq    $7, %r12
    jb      .Lvar_loop

    #---------------- monotonicity check ----------------
    # Need the opposite-side reconstruction too.
    # (q+ - q0)(q0 - q-) <= 0  ->  both become q0.
    # We recompute the other side's value per variable.
    pushq   %r14
    pushq   %r15
    # compute opposite reconstruction into OFF_SAVE+64 .. (7 doubles)
    xorl    %eax, %eax
    movl    %r14d, %ecx
    xorl    $1, %ecx
    movl    %ecx, %r14d
    leaq    OFF_SAVE+64(%rbp), %r15
    # run variable loop again (same flattening already in OFF_SAVE+0)
    xorl    %r12d, %r12d
    jmp     .Lvar_loop2

.Lvar_loop2:
    movq    %r13, %rsi
    leaq    (%rsi,%r12,8), %rdi
    vmovsd  -112(%rdi), %xmm0
    vmovsd  -56(%rdi), %xmm1
    vmovsd  0(%rdi), %xmm2
    vmovsd  56(%rdi), %xmm3
    vmovsd  112(%rdi), %xmm4

    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmovsd  .LC_four(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vmovsd  .LC_three(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5                 # beta1

    vaddsd  %xmm2, %xmm2, %xmm6
    vsubsd  %xmm6, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6                 # beta2

    vaddsd  %xmm3, %xmm3, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_13_12(%rip), %xmm7, %xmm7
    vmovsd  .LC_three(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  .LC_four(%rip), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC_quarter(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7                 # beta3

    vsubsd  %xmm7, %xmm5, %xmm8
    vandpd  .LC_absmask(%rip), %xmm8, %xmm8     # tau5

    vmovsd  .LC_eps36(%rip), %xmm9
    vmovsd  .LC_one(%rip), %xmm10
    vaddsd  %xmm9, %xmm5, %xmm11
    vdivsd  %xmm11, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11
    vaddsd  %xmm9, %xmm6, %xmm12
    vdivsd  %xmm12, %xmm8, %xmm12
    vaddsd  %xmm10, %xmm12, %xmm12
    vaddsd  %xmm9, %xmm7, %xmm13
    vdivsd  %xmm13, %xmm8, %xmm13
    vaddsd  %xmm10, %xmm13, %xmm13

    testl   %r14d, %r14d
    jz      .Lminus_g2
    vmovsd  .LC_p1(%rip), %xmm14
    vmovsd  .LC_p6(%rip), %xmm15
    vmovsd  .LC_p3(%rip), %xmm9
    jmp     .Lg_done2
.Lminus_g2:
    vmovsd  .LC_p3(%rip), %xmm14
    vmovsd  .LC_p6(%rip), %xmm15
    vmovsd  .LC_p1(%rip), %xmm9
.Lg_done2:
    vmulsd  %xmm14, %xmm11, %xmm11
    vmulsd  %xmm15, %xmm12, %xmm12
    vmulsd  %xmm9,  %xmm13, %xmm13
    vaddsd  %xmm12, %xmm11, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vdivsd  %xmm14, %xmm11, %xmm11
    vdivsd  %xmm14, %xmm12, %xmm12
    vdivsd  %xmm14, %xmm13, %xmm13

    testl   %r14d, %r14d
    jz      .Lpoly_minus2
    vmovsd  .LC_1_3(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .LC_7_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC_11_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC_1_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  .LC_5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmovsd  .LC_1_3(%rip), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm6
    vmovsd  .LC_1_3(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vmovsd  .LC_5_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  .LC_1_6(%rip), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    jmp     .Lpoly_done2
.Lpoly_minus2:
    vmovsd  .LC_1_6(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .LC_5_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  .LC_1_3(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm5
    vmovsd  .LC_1_3(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  .LC_5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC_1_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC_11_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vmovsd  .LC_7_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmovsd  .LC_1_3(%rip), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
.Lpoly_done2:
    vmulsd  %xmm11, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5

    vmovsd  OFF_SAVE+0(%rbp), %xmm8
    vmulsd  %xmm8, %xmm5, %xmm5
    vmovsd  .LC_one(%rip), %xmm9
    vsubsd  %xmm8, %xmm9, %xmm9
    vmulsd  %xmm2, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm5, %xmm5

    vmovsd  %xmm5, (%r15,%r12,8)

    incq    %r12
    cmpq    $7, %r12
    jb      .Lvar_loop2

    popq    %r15
    popq    %r14

    # now: (%r15) holds the requested side; OFF_SAVE+64 holds the other side
    # determine which is q+ and which is q-
    xorl    %r12d, %r12d
.Lmono_loop:
    movq    %r13, %rsi
    vmovsd  (%rsi,%r12,8), %xmm2                # q0
    vmovsd  (%r15,%r12,8), %xmm0                # requested side value
    vmovsd  OFF_SAVE+64(%rbp,%r12,8), %xmm1     # other side value
    testl   %r14d, %r14d
    jz      .Lmono_swap
    # r14=1: xmm0 = q+, xmm1 = q-
    vsubsd  %xmm2, %xmm0, %xmm3                 # q+ - q0
    vsubsd  %xmm1, %xmm2, %xmm4                 # q0 - q-
    jmp     .Lmono_test
.Lmono_swap:
    # r14=0: xmm0 = q-, xmm1 = q+
    vsubsd  %xmm2, %xmm1, %xmm3                 # q+ - q0
    vsubsd  %xmm0, %xmm2, %xmm4                 # q0 - q-
.Lmono_test:
    vmulsd  %xmm4, %xmm3, %xmm3
    vxorpd  %xmm5, %xmm5, %xmm5
    vcomisd %xmm5, %xmm3
    ja      .Lmono_next
    vmovsd  %xmm2, (%r15,%r12,8)
.Lmono_next:
    incq    %r12
    cmpq    $7, %r12
    jb      .Lmono_loop

    popq    %r13
    popq    %r12
    popq    %rbx
    ret

#==========================================================
    .section .rodata
    .align 32
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_half:       .double 0.5
.LC_one:        .double 1.0
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_quarter:    .double 0.25
.LC_13_12:      .double 1.0833333333333333333333333333333
.LC_1_3:        .double 0.33333333333333333333333333333333
.LC_1_6:        .double 0.16666666666666666666666666666667
.LC_5_6:        .double 0.83333333333333333333333333333333
.LC_7_6:        .double 1.1666666666666666666666666666667
.LC_11_6:       .double 1.8333333333333333333333333333333
.LC_p1:         .double 0.1
.LC_p3:         .double 0.3
.LC_p6:         .double 0.6
.LC_p75:        .double 0.75
.LC_p85:        .double 0.85
.LC_inv010:     .double 10.0
.LC_inv050:     .double 2.0
.LC_eta:        .double 1e-99
.LC_eps36:      .double 1e-36
