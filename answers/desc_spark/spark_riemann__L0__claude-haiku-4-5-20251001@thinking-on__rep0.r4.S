.section .rodata
.align 8
.LC0:
    .double 0.5

.text
.globl spark_riemann
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $320, %rsp
    
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux
    
    movsd %xmm0, -8(%rbp)     # Save tiny
    
    xor %r10d, %r10d          # f = 0
    
.Lloop_f:
    cmp %r10d, %edi           # f <= n?
    jg .Lloop_end
    
    # Calculate pointers
    # L = qp + 7*f
    mov %r10, %rax
    imul $56, %rax            # 7*8 = 56
    lea (%rdx, %rax), %r11    # r11 = L
    
    # R = qm + 7*(f+1)
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    lea (%rsi, %rax), %r12    # r12 = R
    
    # F = flux + 5*f
    mov %r10, %rax
    imul $40, %rax            # 5*8 = 40
    lea (%r9, %rax), %r13     # r13 = F
    
    # Load left state from qp + 7*f
    movsd 0(%r11), %xmm1      # rL
    movsd 8(%r11), %xmm2      # uL
    movsd 16(%r11), %xmm0
    movsd %xmm0, -256(%rbp)   # vL
    movsd 24(%r11), %xmm0
    movsd %xmm0, -264(%rbp)   # wL
    movsd 32(%r11), %xmm3     # pL
    movsd 40(%r11), %xmm8     # gammaL
    movsd 48(%r11), %xmm9     # rhoEL
    
    # Load right state from qm + 7*(f+1)
    movsd 0(%r12), %xmm4      # rR
    movsd 8(%r12), %xmm5      # uR
    movsd 16(%r12), %xmm0
    movsd %xmm0, -272(%rbp)   # vR
    movsd 24(%r12), %xmm0
    movsd %xmm0, -280(%rbp)   # wR
    movsd 32(%r12), %xmm6     # pR
    movsd 40(%r12), %xmm10    # gammaR
    movsd 48(%r12), %xmm11    # rhoER
    
    movsd -8(%rbp), %xmm0     # tiny
    xorpd %xmm7, %xmm7        # 0.0
    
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
    mulsd %xmm3, %xmm12       # gammaL * pL
    divsd %xmm1, %xmm12       # gammaL * pL / rL
    sqrtsd %xmm12, %xmm12     # cL
    
    movsd %xmm10, %xmm13
    mulsd %xmm6, %xmm13       # gammaR * pR
    divsd %xmm4, %xmm13       # gammaR * pR / rR
    sqrtsd %xmm13, %xmm13     # cR
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm2, %xmm14
    subsd %xmm12, %xmm14      # uL - cL
    movsd %xmm5, %xmm15
    subsd %xmm13, %xmm15      # uR - cR
    comisd %xmm15, %xmm14
    jle .Luse_14_SL
    movsd %xmm15, %xmm14
.Luse_14_SL:                   # SL in xmm14
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm2, %xmm0
    addsd %xmm12, %xmm0       # uL + cL
    movsd %xmm5, %xmm15
    addsd %xmm13, %xmm15      # uR + cR
    comisd %xmm15, %xmm0
    jge .Luse_0_SR
    movsd %xmm15, %xmm0
.Luse_0_SR:                    # SR in xmm0
    movsd %xmm0, -304(%rbp)
    
    # Calculate u2L
    movsd -256(%rbp), %xmm15  # vL
    movsd -264(%rbp), %xmm13  # wL
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12       # uL^2
    movsd %xmm15, %xmm0
    mulsd %xmm15, %xmm0       # vL^2
    addsd %xmm0, %xmm12
    movsd %xmm13, %xmm0
    mulsd %xmm13, %xmm0       # wL^2
    addsd %xmm0, %xmm12
    movsd %xmm12, -288(%rbp)
    
    # Calculate u2R
    movsd -272(%rbp), %xmm15  # vR
    movsd -280(%rbp), %xmm13  # wR
    movsd %xmm5, %xmm12
    mulsd %xmm5, %xmm12       # uR^2
    movsd %xmm15, %xmm0
    mulsd %xmm15, %xmm0       # vR^2
    addsd %xmm0, %xmm12
    movsd %xmm13, %xmm0
    mulsd %xmm13, %xmm0       # wR^2
    addsd %xmm0, %xmm12
    movsd %xmm12, -296(%rbp)
    
    # Store UL
    movsd %xmm1, -16(%rbp)          # UL[0] = rL
    movsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, -24(%rbp)         # UL[1] = rL*uL
    movsd %xmm1, %xmm12
    movsd -256(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd %xmm12, -32(%rbp)         # UL[2] = rL*vL
    movsd %xmm1, %xmm12
    movsd -264(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd %xmm12, -40(%rbp)         # UL[3] = rL*wL
    movsd %xmm1, %xmm12
    movsd -288(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd .LC0(%rip), %xmm0
    mulsd %xmm0, %xmm12
    addsd %xmm9, %xmm12
    movsd %xmm12, -48(%rbp)         # UL[4] = 0.5*rL*u2L + rhoEL
    
    # Store UR
    movsd %xmm4, -64(%rbp)          # UR[0] = rR
    movsd %xmm4, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm12, -72(%rbp)         # UR[1] = rR*uR
    movsd %xmm4, %xmm12
    movsd -272(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd %xmm12, -80(%rbp)         # UR[2] = rR*vR
    movsd %xmm4, %xmm12
    movsd -280(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd %xmm12, -88(%rbp)         # UR[3] = rR*wR
    movsd %xmm4, %xmm12
    movsd -296(%rbp), %xmm0
    mulsd %xmm0, %xmm12
    movsd .LC0(%rip), %xmm0
    mulsd %xmm0, %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, -96(%rbp)         # UR[4] = 0.5*rR*u2R + rhoER
    
    # Store FL
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0              # rL*uL
    movsd %xmm0, -112(%rbp)         # FL[0]
    movsd %xmm0, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm3, %xmm12
    movsd %xmm12, -120(%rbp)        # FL[1] = rL*uL*uL + pL
    movsd %xmm0, %xmm12
    movsd -256(%rbp), %xmm15
    mulsd %xmm15, %xmm12
    movsd %xmm12, -128(%rbp)        # FL[2] = rL*uL*vL
    movsd %xmm0, %xmm12
    movsd -264(%rbp), %xmm15
    mulsd %xmm15, %xmm12
    movsd %xmm12, -136(%rbp)        # FL[3] = rL*uL*wL
    movsd -48(%rbp), %xmm12
    addsd %xmm3, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, -144(%rbp)        # FL[4] = (UL[4] + pL)*uL
    
    # Store FR
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0              # rR*uR
    movsd %xmm0, -160(%rbp)         # FR[0]
    movsd %xmm0, %xmm12
    mulsd %xmm5, %xmm12
    addsd %xmm6, %xmm12
    movsd %xmm12, -168(%rbp)        # FR[1] = rR*uR*uR + pR
    movsd %xmm0, %xmm12
    movsd -272(%rbp), %xmm15
    mulsd %xmm15, %xmm12
    movsd %xmm12, -176(%rbp)        # FR[2] = rR*uR*vR
    movsd %xmm0, %xmm12
    movsd -280(%rbp), %xmm15
    mulsd %xmm15, %xmm12
    movsd %xmm12, -184(%rbp)        # FR[3] = rR*uR*wR
    movsd -96(%rbp), %xmm12
    addsd %xmm6, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm12, -192(%rbp)        # FR[4] = (UR[4] + pR)*uR
    
    # Check hybrid
    cmp $0, %r8d
    je .Lno_hybrid
    
    movq (%rcx, %r10, 8), %rax
    movq 8(%rcx, %r10, 8), %r11
    orq %r11, %rax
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
    
    movsd -304(%rbp), %xmm0
    movsd %xmm0, %xmm12
    subsd %xmm14, %xmm12
    movsd %xmm0, %xmm13
    mulsd %xmm14, %xmm13
    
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
    
    movsd -304(%rbp), %xmm0
    movsd %xmm0, %xmm12
    subsd %xmm14, %xmm12
    movsd %xmm0, %xmm13
    mulsd %xmm14, %xmm13
    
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
    
    movsd -304(%rbp), %xmm0
    movsd %xmm0, %xmm12
    subsd %xmm14, %xmm12
    movsd %xmm0, %xmm13
    mulsd %xmm14, %xmm13
    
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
    
    movsd -304(%rbp), %xmm0
    movsd %xmm0, %xmm12
    subsd %xmm14, %xmm12
    movsd %xmm0, %xmm13
    mulsd %xmm14, %xmm13
    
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
    subsd %xmm6, %xmm11          # qs numerator
    
    movsd %xmm4, %xmm15
    mulsd %xmm13, %xmm15
    movsd %xmm1, %xmm10
    mulsd %xmm12, %xmm10
    subsd %xmm10, %xmm15         # qs denominator
    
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
