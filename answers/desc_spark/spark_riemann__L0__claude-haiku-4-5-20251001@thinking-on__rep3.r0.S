.section .text
.globl spark_riemann

spark_riemann:
    # Parameters: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $320, %rsp
    
    # Save parameters
    mov %rdi, %r12              # n
    mov %rsi, %r13              # qm
    mov %rdx, %r14              # qp
    mov %rcx, %r15              # shock
    mov %r8, %rbx               # hybrid
    mov %r9, -16(%rbp)          # flux
    movsd %xmm0, -24(%rbp)      # tiny
    
    xor %r10d, %r10d            # f = 0
    jmp .Lfor_f_cond
    
.Lfor_f_body:
    # Calculate pointers: L=qp+7*f*8, R=qm+7*(f+1)*8, F=flux+5*f*8
    mov %r10, %rax
    imul $56, %rax              # 56 = 7*8
    mov %rax, %rcx
    lea (%r14, %rcx), %r8       # L
    
    lea 56(%r8), %r9            # R = L + 56
    
    mov %r10, %rax
    imul $40, %rax              # 40 = 5*8
    mov -16(%rbp), %r11
    lea (%r11, %rax), %r11      # F
    
    # Load L state
    movsd 0(%r8), %xmm1         # rL
    movsd 8(%r8), %xmm2         # uL
    movsd 16(%r8), %xmm14       # vL
    movsd 24(%r8), %xmm13       # wL
    movsd 32(%r8), %xmm3        # pL
    movsd 40(%r8), %xmm15       # gammaL
    movsd 48(%r8), %xmm12       # rhoeL
    
    # Load R state
    movsd 0(%r9), %xmm4         # rR
    movsd 8(%r9), %xmm5         # uR
    movsd 16(%r9), %xmm7        # vR
    movsd 24(%r9), %xmm6        # wR
    movsd 32(%r9), %xmm10       # pR
    
    movsd -24(%rbp), %xmm0      # tiny
    xorpd %xmm11, %xmm11        # 0
    
    # Check tiny condition
    xor %eax, %eax
    ucomisd %xmm0, %xmm1
    jna .Ltiny_skip_rL
    ucomisd %xmm11, %xmm1
    jna .Ltiny_skip_rL
    mov $1, %eax
.Ltiny_skip_rL:
    cmp $1, %eax
    je .Lset_zero
    
    ucomisd %xmm0, %xmm4
    jna .Ltiny_skip_rR
    ucomisd %xmm11, %xmm4
    jna .Ltiny_skip_rR
    mov $1, %eax
.Ltiny_skip_rR:
    cmp $1, %eax
    je .Lset_zero
    
    ucomisd %xmm0, %xmm3
    jna .Ltiny_skip_pL
    ucomisd %xmm11, %xmm3
    jna .Ltiny_skip_pL
    mov $1, %eax
.Ltiny_skip_pL:
    cmp $1, %eax
    je .Lset_zero
    
    ucomisd %xmm0, %xmm10
    jna .Ltiny_skip_pR
    ucomisd %xmm11, %xmm10
    jna .Ltiny_skip_pR
    mov $1, %eax
.Ltiny_skip_pR:
    cmp $1, %eax
    je .Lset_zero
    
    # Compute sound speeds
    movsd %xmm15, %xmm8         # gammaL
    mulsd %xmm3, %xmm8
    divsd %xmm1, %xmm8
    sqrtsd %xmm8, %xmm8         # cL
    
    movsd 40(%r9), %xmm9        # gammaR
    mulsd %xmm10, %xmm9
    divsd %xmm4, %xmm9
    sqrtsd %xmm9, %xmm9         # cR
    
    # Compute wave speeds SL, SR
    movsd %xmm2, %xmm15         # uL
    subsd %xmm8, %xmm15         # uL - cL
    movsd %xmm5, %xmm8          # uR
    subsd %xmm9, %xmm8          # uR - cR
    movsd %xmm15, %xmm0
    ucomisd %xmm8, %xmm0
    cmovbe %xmm8, %xmm15        # SL = min(uL-cL, uR-cR)
    movsd %xmm15, -32(%rbp)     # SL
    
    movsd %xmm2, %xmm15         # uL
    addsd 40(%r8), %xmm15       # uL + cL (40(%r8) is gammaL, but I need cL again)
    
    # Recompute sound speeds since we overwrote them
    movsd 40(%r8), %xmm8        # gammaL
    mulsd %xmm3, %xmm8
    divsd %xmm1, %xmm8
    sqrtsd %xmm8, %xmm8         # cL
    
    movsd 40(%r9), %xmm9        # gammaR
    mulsd %xmm10, %xmm9
    divsd %xmm4, %xmm9
    sqrtsd %xmm9, %xmm9         # cR
    
    movsd %xmm2, %xmm15         # uL
    addsd %xmm8, %xmm15         # uL + cL
    movsd %xmm5, %xmm8          # uR
    addsd %xmm9, %xmm8          # uR + cR
    movsd %xmm15, %xmm0
    ucomisd %xmm8, %xmm0
    cmovae %xmm15, %xmm8        # SR = max(uL+cL, uR+cR)
    movsd %xmm8, -40(%rbp)      # SR
    
    # Calculate u2L, u2R
    movsd 8(%r8), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r8), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm0
    movsd 24(%r8), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm0         # u2L
    movsd %xmm0, -48(%rbp)
    
    movsd 8(%r9), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r9), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm0
    movsd 24(%r9), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm0         # u2R
    movsd %xmm0, -56(%rbp)
    
    # Build UL, UR, FL, FR arrays on stack
    movsd %xmm1, -64(%rbp)      # UL[0]
    movsd %xmm1, %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, -72(%rbp)      # UL[1]
    movsd %xmm1, %xmm0
    mulsd 16(%r8), %xmm0
    movsd %xmm0, -80(%rbp)      # UL[2]
    movsd %xmm1, %xmm0
    mulsd 24(%r8), %xmm0
    movsd %xmm0, -88(%rbp)      # UL[3]
    movsd 0.5, %xmm0
    mulsd %xmm1, %xmm0
    mulsd -48(%rbp), %xmm0
    addsd 48(%r8), %xmm0
    movsd %xmm0, -96(%rbp)      # UL[4]
    
    movsd %xmm4, -104(%rbp)     # UR[0]
    movsd %xmm4, %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, -112(%rbp)     # UR[1]
    movsd %xmm4, %xmm0
    mulsd 16(%r9), %xmm0
    movsd %xmm0, -120(%rbp)     # UR[2]
    movsd %xmm4, %xmm0
    mulsd 24(%r9), %xmm0
    movsd %xmm0, -128(%rbp)     # UR[3]
    movsd 0.5, %xmm0
    mulsd %xmm4, %xmm0
    mulsd -56(%rbp), %xmm0
    addsd 48(%r9), %xmm0
    movsd %xmm0, -136(%rbp)     # UR[4]
    
    # FL
    movsd -72(%rbp), %xmm0      # rL*uL
    movsd %xmm0, -144(%rbp)     # FL[0]
    movsd %xmm0, %xmm15
    mulsd 8(%r8), %xmm15
    addsd %xmm3, %xmm15
    movsd %xmm15, -152(%rbp)    # FL[1]
    movsd %xmm0, %xmm15
    mulsd 16(%r8), %xmm15
    movsd %xmm15, -160(%rbp)    # FL[2]
    movsd %xmm0, %xmm15
    mulsd 24(%r8), %xmm15
    movsd %xmm15, -168(%rbp)    # FL[3]
    movsd -96(%rbp), %xmm15
    addsd %xmm3, %xmm15
    mulsd 8(%r8), %xmm15
    movsd %xmm15, -176(%rbp)    # FL[4]
    
    # FR
    movsd -112(%rbp), %xmm0     # rR*uR
    movsd %xmm0, -184(%rbp)     # FR[0]
    movsd %xmm0, %xmm15
    mulsd 8(%r9), %xmm15
    addsd %xmm10, %xmm15
    movsd %xmm15, -192(%rbp)    # FR[1]
    movsd %xmm0, %xmm15
    mulsd 16(%r9), %xmm15
    movsd %xmm15, -200(%rbp)    # FR[2]
    movsd %xmm0, %xmm15
    mulsd 24(%r9), %xmm15
    movsd %xmm15, -208(%rbp)    # FR[3]
    movsd -136(%rbp), %xmm15
    addsd %xmm10, %xmm15
    mulsd 8(%r9), %xmm15
    movsd %xmm15, -216(%rbp)    # FR[4]
    
    # Check hybrid mode with shock detection
    cmp $0, %rbx
    je .Lno_hybrid
    mov %r10, %rax
    mov (%r15, %rax, 8), %rcx
    cmp $1, %rcx
    je .Lhybrid_shock
    mov %r10, %rax
    add $1, %rax
    mov (%r15, %rax, 8), %rcx
    cmp $1, %rcx
    je .Lhybrid_shock
    jmp .Lno_hybrid
    
.Lhybrid_shock:
    movsd -32(%rbp), %xmm0      # SL
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm0
    ja .Lhybrid_use_L
    
    movsd -40(%rbp), %xmm0      # SR
    ucomisd %xmm15, %xmm0
    jb .Lhybrid_use_R
    
    # Hybrid HLLC
    movsd -40(%rbp), %xmm15     # SR
    subsd -32(%rbp), %xmm15     # SR - SL
    
    movsd -32(%rbp), %xmm8      # SL
    negsd %xmm8
    
    movsd -144(%rbp), %xmm0
    mulsd %xmm15, %xmm0
    movsd -184(%rbp), %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm0
    
    movsd -104(%rbp), %xmm14
    subsd -64(%rbp), %xmm14
    mulsd -32(%rbp), %xmm14
    mulsd -40(%rbp), %xmm14
    addsd %xmm14, %xmm0
    
    divsd %xmm15, %xmm0
    movsd %xmm0, 0(%r11)
    
    movsd -152(%rbp), %xmm0
    mulsd %xmm15, %xmm0
    movsd -192(%rbp), %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm0
    movsd -112(%rbp), %xmm14
    subsd -72(%rbp), %xmm14
    mulsd -32(%rbp), %xmm14
    mulsd -40(%rbp), %xmm14
    addsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 8(%r11)
    
    movsd -160(%rbp), %xmm0
    mulsd %xmm15, %xmm0
    movsd -200(%rbp), %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm0
    movsd -120(%rbp), %xmm14
    subsd -80(%rbp), %xmm14
    mulsd -32(%rbp), %xmm14
    mulsd -40(%rbp), %xmm14
    addsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 16(%r11)
    
    movsd -168(%rbp), %xmm0
    mulsd %xmm15, %xmm0
    movsd -208(%rbp), %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm0
    movsd -128(%rbp), %xmm14
    subsd -88(%rbp), %xmm14
    mulsd -32(%rbp), %xmm14
    mulsd -40(%rbp), %xmm14
    addsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 24(%r11)
    
    movsd -176(%rbp), %xmm0
    mulsd %xmm15, %xmm0
    movsd -216(%rbp), %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm0
    movsd -136(%rbp), %xmm14
    subsd -96(%rbp), %xmm14
    mulsd -32(%rbp), %xmm14
    mulsd -40(%rbp), %xmm14
    addsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 32(%r11)
    
    jmp .Lnext_f
    
.Lhybrid_use_L:
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Lhybrid_use_R:
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Lno_hybrid:
    movsd -32(%rbp), %xmm0      # SL
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm0
    jae .Luse_L_flux
    
    movsd -40(%rbp), %xmm0      # SR
    ucomisd %xmm15, %xmm0
    jb .Luse_R_flux
    
    # HLLC solver
    movsd -112(%rbp), %xmm0     # UR[1]
    movsd -32(%rbp), %xmm14
    subsd 8(%r9), %xmm14        # SR - uR
    mulsd %xmm14, %xmm0
    
    movsd -72(%rbp), %xmm14     # UL[1]
    movsd -32(%rbp), %xmm8
    subsd 8(%r8), %xmm8         # SL - uL
    mulsd %xmm8, %xmm14
    
    subsd %xmm14, %xmm0
    
    movsd %xmm4, %xmm14
    movsd -40(%rbp), %xmm8
    subsd 8(%r9), %xmm8
    mulsd %xmm14, %xmm8
    
    movsd %xmm1, %xmm14
    movsd -32(%rbp), %xmm9
    subsd 8(%r8), %xmm9
    mulsd %xmm14, %xmm9
    
    subsd %xmm9, %xmm8
    addsd %xmm3, %xmm8
    subsd %xmm10, %xmm8
    
    divsd %xmm8, %xmm0
    movsd %xmm0, -224(%rbp)     # qs
    
    # nL = SL - uL, dL = SL - qs, nR = SR - uR, dR = SR - qs
    movsd -32(%rbp), %xmm0
    subsd 8(%r8), %xmm0
    movsd %xmm0, -232(%rbp)     # nL
    
    movsd -32(%rbp), %xmm0
    subsd -224(%rbp), %xmm0
    movsd %xmm0, -240(%rbp)     # dL
    
    movsd -40(%rbp), %xmm0
    subsd 8(%r9), %xmm0
    movsd %xmm0, -248(%rbp)     # nR
    
    movsd -40(%rbp), %xmm0
    subsd -224(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)     # dR
    
    # ps = rL * nL * (qs - uL) + pL
    movsd %xmm1, %xmm0
    mulsd -232(%rbp), %xmm0
    movsd -224(%rbp), %xmm14
    subsd 8(%r8), %xmm14
    mulsd %xmm14, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, -264(%rbp)     # ps
    
    movsd -224(%rbp), %xmm0
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm0
    jae .Lstar_L
    
    movsd -40(%rbp), %xmm0
    ucomisd %xmm15, %xmm0
    jb .Lstar_R
    
    # Use right star state
    movsd -40(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)     # S
    
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)     # US[0] temp
    jmp .Lcompute_star
    
.Lstar_L:
    movsd -32(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)     # S
    
    movsd -64(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)     # US[0] temp
    jmp .Lcompute_star
    
.Lstar_R:
    movsd -40(%rbp), %xmm0
    ucomisd %xmm15, %xmm0
    jbe .Luse_R_flux
    
    movsd -40(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)     # S
    
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)     # US[0] temp
    
.Lcompute_star:
    movsd -224(%rbp), %xmm0
    ucomisd %xmm15, %xmm0
    jb .Luse_right_star
    
    # Use left star state
    movsd -64(%rbp), %xmm0
    movsd -232(%rbp), %xmm14
    divsd -240(%rbp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, -288(%rbp)     # US[0]
    
    movsd %xmm0, %xmm14
    mulsd -224(%rbp), %xmm14
    movsd %xmm14, -296(%rbp)    # US[1]
    
    movsd -80(%rbp), %xmm0
    movsd -232(%rbp), %xmm14
    divsd -240(%rbp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, -304(%rbp)     # US[2]
    
    movsd -88(%rbp), %xmm0
    movsd -232(%rbp), %xmm14
    divsd -240(%rbp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, -312(%rbp)     # US[3]
    
    movsd -96(%rbp), %xmm0
    movsd -232(%rbp), %xmm14
    divsd -240(%rbp), %xmm14
    mulsd %xmm14, %xmm0
    movsd -264(%rbp), %xmm14
    mulsd -224(%rbp), %xmm14
    movsd -144(%rbp), %xmm8
    mulsd 8(%r8), %xmm8
    subsd %xmm8, %xmm14
    divsd -240(%rbp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, -320(%rbp)     # US[4]
    
    movsd -144(%rbp), %xmm0
    movsd -32(%rbp), %xmm14
    movsd -288(%rbp), %xmm8
    subsd -64(%rbp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 0(%r11)
    
    movsd -152(%rbp), %xmm0
    movsd -32(%rbp), %xmm14
    movsd -296(%rbp), %xmm8
    subsd -72(%rbp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 8(%r11)
    
    movsd -160(%rbp), %xmm0
    movsd -32(%rbp), %xmm14
    movsd -304(%rbp), %xmm8
    subsd -80(%rbp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 16(%r11)
    
    movsd -168(%rbp), %xmm0
    movsd -32(%rbp), %xmm14
    movsd -312(%rbp), %xmm8
    subsd -88(%rbp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 24(%r11)
    
    movsd -176(%rbp), %xmm0
    movsd -32(%rbp), %xmm14
    movsd -320(%rbp), %xmm8
    subsd -96(%rbp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 32(%r11)
    
    jmp .Lnext_f
    
.Luse_right_star:
    movsd -104(%rbp), %xmm0
    movsd -248(%rbp), %xmm14
    divsd -256(%rbp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, -288(%rbp)     # US[0]
    
    movsd %xmm0, %xmm14
    mulsd -224(%rbp), %xmm14
    movsd %xmm14, -296(%rbp)    # US[1]
    
    movsd -120(%rbp), %xmm0
    movsd -248(%rbp), %xmm14
    divsd -256(%rbp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, -304(%rbp)     # US[2]
    
    movsd -128(%rbp), %xmm0
    movsd -248(%rbp), %xmm14
    divsd -256(%rbp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, -312(%rbp)     # US[3]
    
    movsd -136(%rbp), %xmm0
    movsd -248(%rbp), %xmm14
    divsd -256(%rbp), %xmm14
    mulsd %xmm14, %xmm0
    movsd -264(%rbp), %xmm14
    mulsd -224(%rbp), %xmm14
    movsd -192(%rbp), %xmm8
    mulsd 8(%r9), %xmm8
    subsd %xmm8, %xmm14
    divsd -256(%rbp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, -320(%rbp)     # US[4]
    
    movsd -184(%rbp), %xmm0
    movsd -40(%rbp), %xmm14
    movsd -288(%rbp), %xmm8
    subsd -104(%rbp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 0(%r11)
    
    movsd -192(%rbp), %xmm0
    movsd -40(%rbp), %xmm14
    movsd -296(%rbp), %xmm8
    subsd -112(%rbp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 8(%r11)
    
    movsd -200(%rbp), %xmm0
    movsd -40(%rbp), %xmm14
    movsd -304(%rbp), %xmm8
    subsd -120(%rbp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 16(%r11)
    
    movsd -208(%rbp), %xmm0
    movsd -40(%rbp), %xmm14
    movsd -312(%rbp), %xmm8
    subsd -128(%rbp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 24(%r11)
    
    movsd -216(%rbp), %xmm0
    movsd -40(%rbp), %xmm14
    movsd -320(%rbp), %xmm8
    subsd -136(%rbp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 32(%r11)
    
    jmp .Lnext_f
    
.Luse_L_flux:
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Luse_R_flux:
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Lset_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
    
.Lnext_f:
    inc %r10d
    
.Lfor_f_cond:
    cmp %r12d, %r10d
    jle .Lfor_f_body
    
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
