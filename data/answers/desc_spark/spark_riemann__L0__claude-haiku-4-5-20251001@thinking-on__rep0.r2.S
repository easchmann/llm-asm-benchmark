.globl spark_riemann
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $320, %rsp
    
    # Stack layout (negative offsets from rbp):
    # -8: tiny
    # -16 to -56: UL[5]
    # -64 to -104: UR[5]
    # -112 to -152: FL[5]
    # -160 to -200: FR[5]
    # -208 to -248: US[5]
    # -256: vL
    # -264: wL
    # -272: vR
    # -280: wR
    # -288: u2L
    # -296: u2R
    # -304: SR
    # -312: half (0.5)
    
    # Initialize half = 0.5
    movsd .LC0(%rip), %xmm0
    movsd %xmm0, -312(%rbp)
    
    movsd %xmm0, -8(%rbp)    # Save tiny
    mov 16(%rbp), %r9        # r9 = flux
    
    xor %r10d, %r10d         # f = 0
    
.Lloop_f:
    cmp %r10d, %edi          # f <= n?
    jg .Lloop_end
    
    # Calculate pointers
    mov %r10d, %eax
    imul $56, %eax           # 7*8 = 56
    lea (%rdx, %rax), %r11   # r11 = L (qp + 7*f)
    
    mov %r10d, %eax
    add $1, %eax
    imul $56, %eax
    lea (%rsi, %rax), %r12   # r12 = R (qm + 7*(f+1))
    
    mov %r10d, %eax
    imul $40, %eax           # 5*8 = 40
    lea (%r9, %rax), %r13    # r13 = F (flux + 5*f)
    
    # Load state variables
    movsd 0(%r11), %xmm1     # rL
    movsd 8(%r11), %xmm2     # uL
    movsd 16(%r11), %xmm0
    movsd %xmm0, -256(%rbp)  # vL
    movsd 24(%r11), %xmm0
    movsd %xmm0, -264(%rbp)  # wL
    movsd 32(%r11), %xmm3    # pL
    movsd 40(%r11), %xmm8    # gammaL
    movsd 48(%r11), %xmm9    # rhoEL
    
    movsd 0(%r12), %xmm4     # rR
    movsd 8(%r12), %xmm5     # uR
    movsd 16(%r12), %xmm0
    movsd %xmm0, -272(%rbp)  # vR
    movsd 24(%r12), %xmm0
    movsd %xmm0, -280(%rbp)  # wR
    movsd 32(%r12), %xmm6    # pR
    movsd 40(%r12), %xmm10   # gammaR
    movsd 48(%r12), %xmm11   # rhoER
    
    movsd -8(%rbp), %xmm0    # tiny
    xorpd %xmm7, %xmm7       # 0.0
    
    # Check for tiny conditions
    movsd %xmm1, %xmm15
    comisd %xmm0, %xmm15
    jae .Lcheck_rR
    comisd %xmm7, %xmm15
    ja .Ltiny_zero
    
.Lcheck_rR:
    movsd %xmm4, %xmm15
    comisd %xmm0, %xmm15
    jae .Lcheck_pL
    comisd %xmm7, %xmm15
    ja .Ltiny_zero
    
.Lcheck_pL:
    movsd %xmm3, %xmm15
    comisd %xmm0, %xmm15
    jae .Lcheck_pR
    comisd %xmm7, %xmm15
    ja .Ltiny_zero
    
.Lcheck_pR:
    movsd %xmm6, %xmm15
    comisd %xmm0, %xmm15
    jae .Lno_tiny
    comisd %xmm7, %xmm15
    jbe .Lno_tiny
    
.Ltiny_zero:
    xorpd %xmm15, %xmm15
    movsd %xmm15, 0(%r13)
    movsd %xmm15, 8(%r13)
    movsd %xmm15, 16(%r13)
    movsd %xmm15, 24(%r13)
    movsd %xmm15, 32(%r13)
    jmp .Lnext_f
    
.Lno_tiny:
    # Compute sound speeds
    movsd %xmm8, %xmm12
    mulsd %xmm3, %xmm12      # gammaL * pL
    divsd %xmm1, %xmm12      # gammaL * pL / rL
    sqrtsd %xmm12, %xmm12    # cL
    
    movsd %xmm10, %xmm13
    mulsd %xmm6, %xmm13      # gammaR * pR
    divsd %xmm4, %xmm13      # gammaR * pR / rR
    sqrtsd %xmm13, %xmm13    # cR
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm2, %xmm14
    subsd %xmm12, %xmm14     # uL - cL
    movsd %xmm5, %xmm15
    subsd %xmm13, %xmm15     # uR - cR
    comisd %xmm15, %xmm14
    jle .Luse_14_SL
    movsd %xmm15, %xmm14
.Luse_14_SL:                 # SL in xmm14
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm2, %xmm0
    addsd %xmm12, %xmm0      # uL + cL
    movsd %xmm5, %xmm15
    addsd %xmm13, %xmm15     # uR + cR
    comisd %xmm15, %xmm0
    jge .Luse_0_SR
    movsd %xmm15, %xmm0
.Luse_0_SR:                  # SR in xmm0
    movsd %xmm0, -304(%rbp)
    
    # Calculate u2L
    movsd -256(%rbp), %xmm15 # vL
    movsd -264(%rbp), %xmm13 # wL
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12      # uL^2
    movsd %xmm15, %xmm0
    mulsd %xmm15, %xmm0      # vL^2
    addsd %xmm0, %xmm12
    movsd %xmm13, %xmm0
    mulsd %xmm13, %xmm0      # wL^2
    addsd %xmm0, %xmm12
    movsd %xmm12, -288(%rbp)
    
    # Calculate u2R
    movsd -272(%rbp), %xmm15 # vR
    movsd -280(%rbp), %xmm13 # wR
    movsd %xmm5, %xmm12
    mulsd %xmm5, %xmm12      # uR^2
    movsd %xmm15, %xmm0
    mulsd %xmm15, %xmm0      # vR^2
    addsd %xmm0, %xmm12
    movsd %xmm13, %xmm0
    mulsd %xmm13, %xmm0      # wR^2
    addsd %xmm0, %xmm12
    movsd %xmm12, -296(%rbp)
    
    # Store UL
    movsd %xmm1, -16(%rbp)           # UL[0]
    movsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, -24(%rbp)          # UL[1]
    movsd %xmm1, %xmm12
    movsd -256(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd %xmm12, -32(%rbp)          # UL[2]
    movsd %xmm1, %xmm12
    movsd -264(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd %xmm12, -40(%rbp)          # UL[3]
    movsd %xmm1, %xmm12
    movsd -288(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd -312(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    addsd %xmm9, %xmm12
    movsd %xmm12, -48(%rbp)          # UL[4]
    
    # Store UR
    movsd %xmm4, -64(%rbp)           # UR[0]
    movsd %xmm4, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm12, -72(%rbp)          # UR[1]
    movsd %xmm4, %xmm12
    movsd -272(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd %xmm12, -80(%rbp)          # UR[2]
    movsd %xmm4, %xmm12
    movsd -280(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd %xmm12, -88(%rbp)          # UR[3]
    movsd %xmm4, %xmm12
    movsd -296(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd -312(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, -96(%rbp)          # UR[4]
    
    # Store FL
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0               # rL*uL
    movsd %xmm0, -112(%rbp)          # FL[0]
    movsd %xmm0, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm3, %xmm12
    movsd %xmm12, -120(%rbp)         # FL[1]
    movsd %xmm0, %xmm12
    movsd -256(%rbp), %xmm15
    mulsd %xmm15, %xmm12
    movsd %xmm12, -128(%rbp)         # FL[2]
    movsd %xmm0, %xmm12
    movsd -264(%rbp), %xmm15
    mulsd %xmm15, %xmm12
    movsd %xmm12, -136(%rbp)         # FL[3]
    movsd -48(%rbp), %xmm12
    addsd %xmm3, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, -144(%rbp)         # FL[4]
    
    # Store FR
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0               # rR*uR
    movsd %xmm0, -160(%rbp)          # FR[0]
    movsd %xmm0, %xmm12
    mulsd %xmm5, %xmm12
    addsd %xmm6, %xmm12
    movsd %xmm12, -168(%rbp)         # FR[1]
    movsd %xmm0, %xmm12
    movsd -272(%rbp), %xmm15
    mulsd %xmm15, %xmm12
    movsd %xmm12, -176(%rbp)         # FR[2]
    movsd %xmm0, %xmm12
    movsd -280(%rbp), %xmm15
    mulsd %xmm15, %xmm12
    movsd %xmm12, -184(%rbp)         # FR[3]
    movsd -96(%rbp), %xmm12
    addsd %xmm6, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm12, -192(%rbp)         # FR[4]
    
    # Check hybrid
    cmp $0, %r8d
    je .Lno_hybrid
    
    mov (%rcx, %r10, 8), %rax
    or 8(%rcx, %r10, 8), %rax
    je .Lno_hybrid
    
    # Hybrid path
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm14
    jbe .Lhybrid_SL_neg
    
    # SL > 0
    movsd -112(%rbp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext_f
    
.Lhybrid_SL_neg:
    movsd -304(%rbp), %xmm0
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm0
    jge .Lhybrid_use_star
    
    # SR < 0
    movsd -160(%rbp), %xmm12
    movsd %xmm12, 0(%r13)
    movsd -168(%rbp), %xmm12
    movsd %xmm12, 8(%r13)
    movsd -176(%rbp), %xmm12
    movsd %xmm12, 16(%r13)
    movsd -184(%rbp), %xmm12
    movsd %xmm12, 24(%r13)
    movsd -192(%rbp), %xmm12
    movsd %xmm12, 32(%r13)
    jmp .Lnext_f
    
.Lhybrid_use_star:
    movsd -304(%rbp), %xmm0
    movsd %xmm0, %xmm12
    subsd %xmm14, %xmm12
    movsd %xmm0, %xmm13
    mulsd %xmm14, %xmm13
    
    movsd %xmm0, %xmm15
    mulsd -112(%rbp), %xmm15
    movsd %xmm14, %xmm11
    mulsd -160(%rbp), %xmm11
    subsd %xmm11, %xmm15
    movsd %xmm13, %xmm11
    movsd -64(%rbp), %xmm10
    subsd -16(%rbp), %xmm10
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm15
    divsd %xmm12, %xmm15
    movsd %xmm15, 0(%r13)
    
    movsd %xmm0, %xmm15
    mulsd -120(%rbp), %xmm15
    movsd %xmm14, %xmm11
    mulsd -168(%rbp), %xmm11
    subsd %xmm11, %xmm15
    movsd %xmm13, %xmm11
    movsd -72(%rbp), %xmm10
    subsd -24(%rbp), %xmm10
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm15
    divsd %xmm12, %xmm15
    movsd %xmm15, 8(%r13)
    
    movsd %xmm0, %xmm15
    mulsd -128(%rbp), %xmm15
    movsd %xmm14, %xmm11
    mulsd -176(%rbp), %xmm11
    subsd %xmm11, %xmm15
    movsd %xmm13, %xmm11
    movsd -80(%rbp), %xmm10
    subsd -32(%rbp), %xmm10
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm15
    divsd %xmm12, %xmm15
    movsd %xmm15, 16(%r13)
    
    movsd %xmm0, %xmm15
    mulsd -136(%rbp), %xmm15
    movsd %xmm14, %xmm11
    mulsd -184(%rbp), %xmm11
    subsd %xmm11, %xmm15
    movsd %xmm13, %xmm11
    movsd -88(%rbp), %xmm10
    subsd -40(%rbp), %xmm10
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm15
    divsd %xmm12, %xmm15
    movsd %xmm15, 24(%r13)
    
    movsd %xmm0, %xmm15
    mulsd -144(%rbp), %xmm15
    movsd %xmm14, %xmm11
    mulsd -192(%rbp), %xmm11
    subsd %xmm11, %xmm15
    movsd %xmm13, %xmm11
    movsd -96(%rbp), %xmm10
    subsd -48(%rbp), %xmm10
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm15
    divsd %xmm12, %xmm15
    movsd %xmm15, 32(%r13)
    
    jmp .Lnext_f
    
.Lno_hybrid:
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm14
    jle .Lcompute_qs
    
    # SL >= 0
    movsd -112(%rbp), %xmm12
    movsd %xmm12, 0(%r13)
    movsd -120(%rbp), %xmm12
    movsd %xmm12, 8(%r13)
    movsd -128(%rbp), %xmm12
    movsd %xmm12, 16(%r13)
    movsd -136(%rbp), %xmm12
    movsd %xmm12, 24(%r13)
    movsd -144(%rbp), %xmm12
    movsd %xmm12, 32(%r13)
    jmp .Lnext_f
    
.Lcompute_qs:
    movsd -304(%rbp), %xmm0      # SR
    
    movsd %xmm0, %xmm13
    subsd %xmm5, %xmm13          # SR - uR = nR
    
    movsd %xmm14, %xmm12
    subsd %xmm2, %xmm12          # SL - uL = nL
    
    movsd %xmm4, %xmm11
    mulsd %xmm5, %xmm11
    mulsd %xmm13, %xmm11
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm12, %xmm15
    subsd %xmm15, %xmm11
    addsd %xmm3, %xmm11
    subsd %xmm6, %xmm11          # ps numerator
    
    movsd %xmm4, %xmm15
    mulsd %xmm13, %xmm15
    movsd %xmm1, %xmm10
    mulsd %xmm12, %xmm10
    subsd %xmm10, %xmm15         # ps denominator
    
    movsd %xmm11, %xmm8
    divsd %xmm15, %xmm8          # qs
    
    movsd %xmm14, %xmm9
    subsd %xmm8, %xmm9           # SL - qs = dL
    movsd %xmm0, %xmm10
    subsd %xmm8, %xmm10          # SR - qs = dR
    
    movsd %xmm1, %xmm11
    mulsd %xmm12, %xmm11
    movsd %xmm8, %xmm15
    subsd %xmm2, %xmm15
    mulsd %xmm15, %xmm11
    addsd %xmm3, %xmm11          # ps
    
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm8
    jge .Lqs_positive
    
    comisd %xmm7, %xmm0          # Compare SR with 0
    jle .Lsr_negative
    
    # qs < 0 and SR >= 0 - use right state
    movsd -64(%rbp), %xmm15      # UR[0]
    movsd %xmm13, %xmm0
    mulsd %xmm0, %xmm15
    divsd %xmm10, %xmm15
    movsd %xmm15, -208(%rbp)
    
    movsd %xmm15, %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -80(%rbp), %xmm15
    movsd %xmm13, %xmm0
    mulsd %xmm0, %xmm15
    divsd %xmm10, %xmm15
    movsd %xmm15, -224(%rbp)
    
    movsd -88(%rbp), %xmm15
    movsd %xmm13, %xmm0
    mulsd %xmm0, %xmm15
    divsd %xmm10, %xmm15
    movsd %xmm15, -232(%rbp)
    
    movsd -96(%rbp), %xmm15
    movsd %xmm13, %xmm0
    mulsd %xmm0, %xmm15
    movsd %xmm11, %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm6, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm0
    divsd %xmm10, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm15, -240(%rbp)
    
    # Reload SR
    movsd -304(%rbp), %xmm0
    
    # F[0] = FR[0] + SR * (US[0] - UR[0])
    movsd -208(%rbp), %xmm7
    subsd -64(%rbp), %xmm7
    movsd %xmm0, %xmm4
    mulsd %xmm7, %xmm4
    addsd -160(%rbp), %xmm4
    movsd %xmm4, 0(%r13)
    
    # F[1]
    movsd -216(%rbp), %xmm7
    subsd -72(%rbp), %xmm7
    movsd %xmm0, %xmm4
    mulsd %xmm7, %xmm4
    addsd -168(%rbp), %xmm4
    movsd %xmm4, 8(%r13)
    
    # F[2]
    movsd -224(%rbp), %xmm7
    subsd -80(%rbp), %xmm7
    movsd %xmm0, %xmm4
    mulsd %xmm7, %xmm4
    addsd -176(%rbp), %xmm4
    movsd %xmm4, 16(%r13)
    
    # F[3]
    movsd -232(%rbp), %xmm7
    subsd -88(%rbp), %xmm7
    movsd %xmm0, %xmm4
    mulsd %xmm7, %xmm4
    addsd -184(%rbp), %xmm4
    movsd %xmm4, 24(%r13)
    
    # F[4]
    movsd -240(%rbp), %xmm7
    subsd -96(%rbp), %xmm7
    movsd %xmm0, %xmm4
    mulsd %xmm7, %xmm4
    addsd -192(%rbp), %xmm4
    movsd %xmm4, 32(%r13)
    
    jmp .Lnext_f
    
.Lsr_negative:
    # SR < 0 - use FR directly
    movsd -160(%rbp), %xmm12
    movsd %xmm12, 0(%r13)
    movsd -168(%rbp), %xmm12
    movsd %xmm12, 8(%r13)
    movsd -176(%rbp), %xmm12
    movsd %xmm12, 16(%r13)
    movsd -184(%rbp), %xmm12
    movsd %xmm12, 24(%r13)
    movsd -192(%rbp), %xmm12
    movsd %xmm12, 32(%r13)
    
    jmp .Lnext_f
    
.Lqs_positive:
    # qs >= 0 - use left state
    movsd -16(%rbp), %xmm15
    movsd %xmm12, %xmm0
    mulsd %xmm0, %xmm15
    divsd %xmm9, %xmm15
    movsd %xmm15, -208(%rbp)
    
    movsd %xmm15, %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -32(%rbp), %xmm15
    movsd %xmm12, %xmm0
    mulsd %xmm0, %xmm15
    divsd %xmm9, %xmm15
    movsd %xmm15, -224(%rbp)
    
    movsd -40(%rbp), %xmm15
    movsd %xmm12, %xmm0
    mulsd %xmm0, %xmm15
    divsd %xmm9, %xmm15
    movsd %xmm15, -232(%rbp)
    
    movsd -48(%rbp), %xmm15
    movsd %xmm12, %xmm0
    mulsd %xmm0, %xmm15
    movsd %xmm11, %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm3, %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm0
    divsd %xmm9, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm15, -240(%rbp)
    
    # F[v] = FL[v] + SL * (US[v] - UL[v])
    # F[0]
    movsd -208(%rbp), %xmm15
    subsd -16(%rbp), %xmm15
    movsd %xmm14, %xmm7
    mulsd %xmm15, %xmm7
    addsd -112(%rbp), %xmm7
    movsd %xmm7, 0(%r13)
    
    # F[1]
    movsd -216(%rbp), %xmm15
    subsd -24(%rbp), %xmm15
    movsd %xmm14, %xmm7
    mulsd %xmm15, %xmm7
    addsd -120(%rbp), %xmm7
    movsd %xmm7, 8(%r13)
    
    # F[2]
    movsd -224(%rbp), %xmm15
    subsd -32(%rbp), %xmm15
    movsd %xmm14, %xmm7
    mulsd %xmm15, %xmm7
    addsd -128(%rbp), %xmm7
    movsd %xmm7, 16(%r13)
    
    # F[3]
    movsd -232(%rbp), %xmm15
    subsd -40(%rbp), %xmm15
    movsd %xmm14, %xmm7
    mulsd %xmm15, %xmm7
    addsd -136(%rbp), %xmm7
    movsd %xmm7, 24(%r13)
    
    # F[4]
    movsd -240(%rbp), %xmm15
    subsd -48(%rbp), %xmm15
    movsd %xmm14, %xmm7
    mulsd %xmm15, %xmm7
    addsd -144(%rbp), %xmm7
    movsd %xmm7, 32(%r13)
    
.Lnext_f:
    inc %r10d
    jmp .Lloop_f
    
.Lloop_end:
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.LC0:
    .double 0.5
