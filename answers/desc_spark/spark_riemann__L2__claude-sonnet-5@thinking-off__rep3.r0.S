# x86-64 GNU assembler, AT&T syntax, Linux System V ABI
# void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#                     long hybrid, double tiny, double *flux)
#
# Args (SysV): rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
#
# Cell layout: 7 doubles per cell: rho, u, v, w, p, gamma, eps
# qm[7*(i+1)+v], qp[7*(i+1)+v] for cell i, -1<=i<=n
# flux[5*f+v] for f in 0..n, between cell f-1 (L=qp) and cell f (R=qm)

    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Stack frame (after sub, relative to rsp):
#  0: n
#  8: qm
# 16: qp
# 24: shock
# 32: hybrid
# 40: tiny
# 48: flux
# 56: f (loop counter)
# 64: rhoL,uL,vL,wL,pL,gammaL,epsL   (7*8 = 56 bytes) -> 64..119
# 120: rhoR,uR,vR,wR,pR,gammaR,epsR  -> 120..175
# 176: SL
# 184: SR
# 192: qstar
# 200: pstar
# 208: EL
# 216: ER
# 224: FL[5]  (40 bytes) 224..263
# 264: FR[5]  (40 bytes) 264..303
# 304: UL[5]  305*8.. actually let's just lay out at 304..343
# 344: UR[5]  344..383
# total needed ~ 400 bytes, round to 416 for alignment

spark_riemann:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $416, %rsp

    movq %rdi, 0(%rsp)      # n
    movq %rsi, 8(%rsp)      # qm
    movq %rdx, 16(%rsp)     # qp
    movq %rcx, 24(%rsp)     # shock
    movq %r8,  32(%rsp)     # hybrid
    movsd %xmm0, 40(%rsp)   # tiny
    movq %r9,  48(%rsp)     # flux

    movq $0, 56(%rsp)       # f = 0

.Lloop_faces:
    movq 0(%rsp), %rax
    cmpq %rax, 56(%rsp)
    jg .Ldone

    movq 56(%rsp), %r12     # f

    # Lbase = qp + 56*f
    movq 16(%rsp), %rbx
    movq %r12, %rax
    imulq $56, %rax, %rax
    addq %rax, %rbx         # rbx = Lbase

    # Rbase = qm + 56*(f+1)
    movq 8(%rsp), %r13
    movq %r12, %rax
    addq $1, %rax
    imulq $56, %rax, %rax
    addq %rax, %r13         # r13 = Rbase

    # Load L state into 64(%rsp)
    movsd 0(%rbx), %xmm0
    movsd %xmm0, 64(%rsp)    # rhoL
    movsd 8(%rbx), %xmm0
    movsd %xmm0, 72(%rsp)    # uL
    movsd 16(%rbx), %xmm0
    movsd %xmm0, 80(%rsp)    # vL
    movsd 24(%rbx), %xmm0
    movsd %xmm0, 88(%rsp)    # wL
    movsd 32(%rbx), %xmm0
    movsd %xmm0, 96(%rsp)    # pL
    movsd 40(%rbx), %xmm0
    movsd %xmm0, 104(%rsp)   # gammaL
    movsd 48(%rbx), %xmm0
    movsd %xmm0, 112(%rsp)   # epsL

    # Load R state into 120(%rsp)
    movsd 0(%r13), %xmm0
    movsd %xmm0, 120(%rsp)   # rhoR
    movsd 8(%r13), %xmm0
    movsd %xmm0, 128(%rsp)   # uR
    movsd 16(%r13), %xmm0
    movsd %xmm0, 136(%rsp)   # vR
    movsd 24(%r13), %xmm0
    movsd %xmm0, 144(%rsp)   # wR
    movsd 32(%r13), %xmm0
    movsd %xmm0, 152(%rsp)   # pR
    movsd 40(%r13), %xmm0
    movsd %xmm0, 160(%rsp)   # gammaR
    movsd 48(%r13), %xmm0
    movsd %xmm0, 168(%rsp)   # epsR

    # Determine flux base pointer for this face
    movq 48(%rsp), %r14
    movq %r12, %rax
    imulq $40, %rax, %rax
    addq %rax, %r14          # r14 = flux + 40*f  (fluxbase)

    # Check degenerate conditions: (0<rho<tiny) or (0<p<tiny) for either side
    movsd 40(%rsp), %xmm15  # tiny

    # helper macro-like checks inline
    # cond_bad = 0
    xor %r15, %r15           # r15 = 0 means not bad, 1 means bad

    # check rhoL
    movsd 64(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe 1f                   # rho<=0 -> not "0<rho<tiny", skip
    comisd %xmm15, %xmm0
    jae 1f                   # rho>=tiny -> skip
    movq $1, %r15
1:
    # check pL
    movsd 96(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe 2f
    comisd %xmm15, %xmm0
    jae 2f
    movq $1, %r15
2:
    # check rhoR
    movsd 120(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe 3f
    comisd %xmm15, %xmm0
    jae 3f
    movq $1, %r15
3:
    # check pR
    movsd 152(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe 4f
    comisd %xmm15, %xmm0
    jae 4f
    movq $1, %r15
4:
    cmpq $1, %r15
    jne .Lnot_degenerate

    # flux = 0 for this face (5 doubles)
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r14)
    movsd %xmm0, 8(%r14)
    movsd %xmm0, 16(%r14)
    movsd %xmm0, 24(%r14)
    movsd %xmm0, 32(%r14)
    jmp .Lface_done

.Lnot_degenerate:
    # Compute aL^2 = gammaL*pL/rhoL ; cL = sqrt
    movsd 104(%rsp), %xmm0   # gammaL
    mulsd 96(%rsp), %xmm0    # * pL
    divsd 64(%rsp), %xmm0    # / rhoL
    sqrtsd %xmm0, %xmm0      # cL
    movsd %xmm0, 176(%rsp)   # store cL temporarily at 176 (SL slot, will overwrite later properly)
    # We'll store cL at a dedicated slot: reuse 384(%rsp)
    movsd %xmm0, 384(%rsp)   # cL

    movsd 160(%rsp), %xmm0   # gammaR
    mulsd 152(%rsp), %xmm0   # * pR
    divsd 120(%rsp), %xmm0   # / rhoR
    sqrtsd %xmm0, %xmm0      # cR
    movsd %xmm0, 392(%rsp)   # cR

    # SL = min(uL-cL, uR-cR)
    movsd 72(%rsp), %xmm0    # uL
    subsd 384(%rsp), %xmm0   # uL-cL
    movsd 128(%rsp), %xmm1   # uR
    subsd 392(%rsp), %xmm1   # uR-cR
    minsd %xmm1, %xmm0
    movsd %xmm0, 176(%rsp)   # SL

    # SR = max(uL+cL, uR+cR)
    movsd 72(%rsp), %xmm0
    addsd 384(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    addsd 392(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 184(%rsp)   # SR

    # EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL
    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0       # uL^2
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1       # vL^2
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm1       # wL^2
    addsd %xmm1, %xmm0
    mulsd 64(%rsp), %xmm0    # * rhoL
    mulsd .Lhalf(%rip), %xmm0
    addsd 112(%rsp), %xmm0   # + epsL
    movsd %xmm0, 208(%rsp)   # EL

    # ER
    movsd 128(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 136(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 120(%rsp), %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd 168(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)   # ER

    # FL = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
    movsd 64(%rsp), %xmm0    # rhoL
    mulsd 72(%rsp), %xmm0    # *uL
    movsd %xmm0, 224(%rsp)   # FL0 = rhoL*uL  (mass flux)
    # FL1 = rhoL*uL*uL + pL
    movsd %xmm0, %xmm1       # rhoL*uL
    mulsd 72(%rsp), %xmm1    # * uL
    addsd 96(%rsp), %xmm1    # + pL
    movsd %xmm1, 232(%rsp)
    # FL2 = rhoL*uL*vL
    movsd %xmm0, %xmm1
    mulsd 80(%rsp), %xmm1
    movsd %xmm1, 240(%rsp)
    # FL3 = rhoL*uL*wL
    movsd %xmm0, %xmm1
    mulsd 88(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    # FL4 = (EL+pL)*uL
    movsd 208(%rsp), %xmm1
    addsd 96(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)

    # FR
    movsd 120(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd %xmm0, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd 152(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)
    movsd %xmm0, %xmm1
    mulsd 136(%rsp), %xmm1
    movsd %xmm1, 280(%rsp)
    movsd %xmm0, %xmm1
    mulsd 144(%rsp), %xmm1
    movsd %xmm1, 288(%rsp)
    movsd 216(%rsp), %xmm1
    addsd 152(%rsp), %xmm1
    mulsd 128(%rsp), %xmm1
    movsd %xmm1, 296(%rsp)

    # UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)
    movsd 64(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    movsd 64(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)

    # UR
    movsd 120(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)
    movsd 120(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)
    movsd 120(%rsp), %xmm0
    mulsd 136(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 120(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)

    # Now decide HLLE vs HLLC based on hybrid and shock flags
    movq 32(%rsp), %rax
    testq %rax, %rax
    jz .Ldo_hllc

    # check shock[f-1+1] = shock[f]  and shock[f+1]
    movq 24(%rsp), %rax       # shock ptr
    movq %r12, %rcx           # f
    movq (%rax,%rcx,8), %rdx  # shock[f]  (this is shock flag for cell f-1, since shock[i+1] corresponds to cell i; cell f-1 -> index f-1+1=f)
    movq %r12, %rcx
    incq %rcx
    movq (%rax,%rcx,8), %rsi  # shock[f+1] corresponds to cell f -> index f+1
    orq %rsi, %rdx
    testq %rdx, %rdx
    jnz .Ldo_hlle
    jmp .Ldo_hllc

.Ldo_hlle:
    # F_HLLE
    movsd 176(%rsp), %xmm14  # SL
    movsd 184(%rsp), %xmm13  # SR
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm14
    ja .Lhlle_FL             # SL > 0 -> F_HLLE = FL

    # check SL<=0 and SR<0
    comisd %xmm0, %xmm13
    jb .Lhlle_FR              # SR<0 (and SL<=0 from above) -> FR

    # else: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
    movsd %xmm13, %xmm1       # SR
    movsd %xmm14, %xmm2       # SL
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3        # SR-SL
    movsd %xmm3, 400(%rsp)    # denom

    xor %rbx, %rbx
.Lhlle_loop:
    cmpq $5, %rbx
    jge .Lface_done
    movsd 224(%rsp,%rbx,8), %xmm4   # FL[i]
    movsd 264(%rsp,%rbx,8), %xmm5   # FR[i]
    movsd 304(%rsp,%rbx,8), %xmm6   # UL[i]
    movsd 344(%rsp,%rbx,8), %xmm7   # UR[i]

    movsd %xmm1, %xmm0       # SR
    mulsd %xmm4, %xmm0       # SR*FL
    movsd %xmm2, %xmm8       # SL
    mulsd %xmm5, %xmm8       # SL*FR
    subsd %xmm8, %xmm0       # SR*FL - SL*FR

    subsd %xmm6, %xmm7       # UR-UL
    movsd %xmm1, %xmm8
    mulsd %xmm2, %xmm8       # SR*SL
    mulsd %xmm7, %xmm8       # SR*SL*(UR-UL)
    addsd %xmm8, %xmm0
    divsd 400(%rsp), %xmm0

    movsd %xmm0, (%r14,%rbx,8)
    incq %rbx
    jmp .Lhlle_loop

.Lhlle_FL:
    xor %rbx, %rbx
.Lhlle_FL_loop:
    cmpq $5, %rbx
    jge .Lface_done
    movsd 224(%rsp,%rbx,8), %xmm0
    movsd %xmm0, (%r14,%rbx,8)
    incq %rbx
    jmp .Lhlle_FL_loop

.Lhlle_FR:
    xor %rbx, %rbx
.Lhlle_FR_loop:
    cmpq $5, %rbx
    jge .Lface_done
    movsd 264(%rsp,%rbx,8), %xmm0
    movsd %xmm0, (%r14,%rbx,8)
    incq %rbx
    jmp .Lhlle_FR_loop

.Ldo_hllc:
    # compute q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
    #              (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd 184(%rsp), %xmm0    # SR
    subsd 128(%rsp), %xmm0    # SR-uR
    movsd %xmm0, %xmm1        # save (SR-uR)
    mulsd 120(%rsp), %xmm0    # rhoR*(SR-uR)
    mulsd 128(%rsp), %xmm0    # rhoR*uR*(SR-uR)   -- wait need rhoR*uR*(SR-uR)
    # Correction: need rhoR*uR*(SR-uR). We computed rhoR*(SR-uR) then multiplied by uR => rhoR*uR*(SR-uR). OK correct actually (order doesn't matter for scalar mult)
    movsd %xmm0, %xmm2        # term1 = rhoR*uR*(SR-uR)

    movsd 176(%rsp), %xmm0    # SL
    subsd 72(%rsp), %xmm0     # SL-uL
    movsd %xmm0, %xmm3        # save (SL-uL)
    mulsd 64(%rsp), %xmm0     # rhoL*(SL-uL)
    mulsd 72(%rsp), %xmm0     # rhoL*uL*(SL-uL)
    movsd %xmm0, %xmm4        # term2 = rhoL*uL*(SL-uL)

    movsd %xmm2, %xmm0
    subsd %xmm4, %xmm0        # term1-term2
    movsd 96(%rsp), %xmm5     # pL
    addsd %xmm5, %xmm0
    movsd 152(%rsp), %xmm5    # pR
    subsd %xmm5, %xmm0        # numerator

    # denominator = rhoR*(SR-uR) - rhoL*(SL-uL)
    movsd 120(%rsp), %xmm5    # rhoR
    mulsd %xmm1, %xmm5        # rhoR*(SR-uR)
    movsd 64(%rsp), %xmm6     # rhoL
    mulsd %xmm3, %xmm6        # rhoL*(SL-uL)
    subsd %xmm6, %xmm5        # denom

    divsd %xmm5, %xmm0        # qstar
    movsd %xmm0, 192(%rsp)    # qstar

    # NL = SL - uL, DL = SL - qstar
    movsd 176(%rsp), %xmm1    # SL
    movsd %xmm1, %xmm2
    subsd 72(%rsp), %xmm2     # NL = SL-uL
    movsd %xmm1, %xmm3
    subsd %xmm0, %xmm3        # DL = SL - qstar

    # pstar = rhoL*NL*(qstar-uL) + pL
    movsd %xmm0, %xmm4        # qstar
    subsd 72(%rsp), %xmm4     # qstar-uL
    movsd 64(%rsp), %xmm5     # rhoL
    mulsd %xmm2, %xmm5        # rhoL*NL
    mulsd %xmm4, %xmm5        # rhoL*NL*(qstar-uL)
    addsd 96(%rsp), %xmm5     # + pL
    movsd %xmm5, 200(%rsp)    # pstar

    # store NL, DL for reuse
    movsd %xmm2, 384(%rsp)    # NL
    movsd %xmm3, 392(%rsp)    # DL

    # NR = SR - uR, DR = SR - qstar
    movsd 184(%rsp), %xmm1    # SR
    movsd %xmm1, %xmm2
    subsd 128(%rsp), %xmm2    # NR
    movsd %xmm1, %xmm3
    subsd 192(%rsp), %xmm3    # DR
    movsd %xmm2, 400(%rsp)    # NR  (reuse slot used earlier for denom in HLLE, fine since separate path)
    movsd %xmm3, 408(%rsp)    # DR

    # Decide branch: SL>=0 -> FL; SL<0 & qstar>=0 -> FL + SL*(ULstar-UL);
    # SL<0,qstar<0,SR>=0 -> FR + SR*(URstar-UR); else FR
    movsd 176(%rsp), %xmm14   # SL
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm14
    jae .Lhllc_FL

    movsd 192(%rsp), %xmm13   # qstar
    comisd %xmm0, %xmm13
    jae .Lhllc_starL

    movsd 184(%rsp), %xmm12   # SR
    comisd %xmm0, %xmm12
    jae .Lhllc_starR

    jmp .Lhllc_FR

.Lhllc_FL:
    xor %rbx, %rbx
.Lhllc_FL_loop:
    cmpq $5, %rbx
    jge .Lface_done
    movsd 224(%rsp,%rbx,8), %xmm0
    movsd %xmm0, (%r14,%rbx,8)
    incq %rbx
    jmp .Lhllc_FL_loop

.Lhllc_FR:
    xor %rbx, %rbx
.Lhllc_FR_loop:
    cmpq $5, %rbx
    jge .Lface_done
    movsd 264(%rsp,%rbx,8), %xmm0
    movsd %xmm0, (%r14,%rbx,8)
    incq %rbx
    jmp .Lhllc_FR_loop

.Lhllc_starL:
    # ULstar components:
    # rho* = rhoL*NL/DL
    movsd 64(%rsp), %xmm0     # rhoL
    mulsd 384(%rsp), %xmm0    # *NL
    divsd 392(%rsp), %xmm0    # /DL
    movsd %xmm0, 416-416(%rsp) # placeholder not used; we'll compute directly per component below
    # We'll just compute each Ustar component and the flux = FL + SL*(Ustar-UL)

    movsd 64(%rsp), %xmm1     # rhoL
    mulsd 384(%rsp), %xmm1    # rhoL*NL
    movsd %xmm1, %xmm2
    divsd 392(%rsp), %xmm2    # rhoNL_over_DL = rho*
    # component0: rho* 
    movsd %xmm2, %xmm3        # rho*
    movsd %xmm3, %xmm0
    subsd 304(%rsp), %xmm0    # rho*-UL0
    mulsd %xmm14, %xmm0       # SL*(..)
    addsd 224(%rsp), %xmm0    # FL0 + ...
    movsd %xmm0, (%r14)

    # component1: rho* * qstar
    movsd %xmm3, %xmm0
    mulsd 192(%rsp), %xmm0    # rho* * qstar
    subsd 312(%rsp), %xmm0    # - UL1
    mulsd %xmm14, %xmm0
    addsd 232(%rsp), %xmm0
    movsd %xmm0, 8(%r14)

    # component2: rhoL*vL*NL/DL
    movsd 64(%rsp), %xmm0     # rhoL
    mulsd 80(%rsp), %xmm0     # *vL
    mulsd 384(%rsp), %xmm0    # *NL
    divsd 392(%rsp), %xmm0    # /DL
    subsd 320(%rsp), %xmm0    # - UL2
    mulsd %xmm14, %xmm0
    addsd 240(%rsp), %xmm0
    movsd %xmm0, 16(%r14)

    # component3: rhoL*wL*NL/DL
    movsd 64(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    mulsd 384(%rsp), %xmm0
    divsd 392(%rsp), %xmm0
    subsd 328(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 248(%rsp), %xmm0
    movsd %xmm0, 24(%r14)

    # component4: (EL*NL + pstar*qstar - pL*uL)/DL
    movsd 208(%rsp), %xmm0    # EL
    mulsd 384(%rsp), %xmm0    # EL*NL
    movsd 200(%rsp), %xmm1    # pstar
    mulsd 192(%rsp), %xmm1    # pstar*qstar
    addsd %xmm1, %xmm0
    movsd 96(%rsp), %xmm1     # pL
    mulsd 72(%rsp), %xmm1     # pL*uL
    subsd %xmm1, %xmm0
    divsd 392(%rsp), %xmm0    # /DL
    subsd 336(%rsp), %xmm0    # - UL4
    mulsd %xmm14, %xmm0
    addsd 256(%rsp), %xmm0
    movsd %xmm0, 32(%r14)

    jmp .Lface_done

.Lhllc_starR:
    movsd 184(%rsp), %xmm15   # SR (keep in xmm15 for use)
    # component0: rho* = rhoR*NR/DR
    movsd 120(%rsp), %xmm1    # rhoR
    mulsd 400(%rsp), %xmm1    # *NR
    movsd %xmm1, %xmm2
    divsd 408(%rsp), %xmm2    # rho*
    movsd %xmm2, %xmm3        # keep rho*

    movsd %xmm3, %xmm0
    subsd 344(%rsp), %xmm0    # - UR0
    mulsd %xmm15, %xmm0       # SR*(..)
    addsd 264(%rsp), %xmm0    # FR0 + ...
    movsd %xmm0, (%r14)

    # component1: rho* * qstar
    movsd %xmm3, %xmm0
    mulsd 192(%rsp), %xmm0
    subsd 352(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 272(%rsp), %xmm0
    movsd %xmm0, 8(%r14)

    # component2: rhoR*vR*NR/DR
    movsd 120(%rsp), %xmm0
    mulsd 136(%rsp), %xmm0
    mulsd 400(%rsp), %xmm0
    divsd 408(%rsp), %xmm0
    subsd 360(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 280(%rsp), %xmm0
    movsd %xmm0, 16(%r14)

    # component3: rhoR*wR*NR/DR
    movsd 120(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    mulsd 400(%rsp), %xmm0
    divsd 408(%rsp), %xmm0
    subsd 368(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 288(%rsp), %xmm0
    movsd %xmm0, 24(%r14)

    # component4: (ER*NR + pstar*qstar - pR*uR)/DR
    movsd 216(%rsp), %xmm0    # ER
    mulsd 400(%rsp), %xmm0    # ER*NR
    movsd 200(%rsp), %xmm1    # pstar
    mulsd 192(%rsp), %xmm1    # pstar*qstar
    addsd %xmm1, %xmm0
    movsd 152(%rsp), %xmm1    # pR
    mulsd 128(%rsp), %xmm1    # pR*uR
    subsd %xmm1, %xmm0
    divsd 408(%rsp), %xmm0
    subsd 376(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 296(%rsp), %xmm0
    movsd %xmm0, 32(%r14)

    jmp .Lface_done

.Lface_done:
    incq 56(%rsp)
    jmp .Lloop_faces

.Ldone:
    add $416, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
