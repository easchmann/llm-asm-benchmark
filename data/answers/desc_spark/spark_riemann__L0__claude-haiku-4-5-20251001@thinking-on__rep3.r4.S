.section .rodata
.align 8
.LC_half: .double 0.5

.section .text
.globl spark_riemann

spark_riemann:
    # System V AMD64 ABI: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, [rsp+8]=flux
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $320, %rsp
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # qm
    mov %rdx, %r14              # qp
    mov %rcx, %r15              # shock
    mov %r8, %rbx               # hybrid
    movsd %xmm0, 0(%rsp)        # tiny
    mov 328(%rsp), %rax         # flux (from 320 bytes alloc + 8 bytes return addr)
    mov %rax, 8(%rsp)           # flux ptr
    
    xor %r10d, %r10d            # f = 0
    jmp .Lfor_cond
    
.Lfor_body:
    # L = qp + 7*8*f = qp + 56*f
    mov %r10, %rax
    imul $56, %rax
    lea (%r14, %rax), %r8
    
    # R = qm + 7*8*(f+1)
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    lea (%r13, %rax), %r9
    
    # F = flux + 5*8*f
    mov %r10, %rax
    imul $40, %rax
    mov 8(%rsp), %r11
    lea (%r11, %rax), %r11      # r11 = F
    
    # Load L and R states
    movsd 0(%r8), %xmm1         # rL
    movsd 8(%r8), %xmm2         # uL
    movsd 16(%r8), %xmm14       # vL
    movsd 24(%r8), %xmm13       # wL
    movsd 32(%r8), %xmm3        # pL
    movsd 40(%r8), %xmm15       # gammaL
    movsd 48(%r8), %xmm12       # rhoeL
    
    movsd 0(%r9), %xmm4         # rR
    movsd 8(%r9), %xmm5         # uR
    movsd 16(%r9), %xmm7        # vR
    movsd 24(%r9), %xmm6        # wR
    movsd 32(%r9), %xmm10       # pR
    movsd 40(%r9), %xmm9        # gammaR
    movsd 48(%r9), %xmm8        # rhoeR
    
    movsd 0(%rsp), %xmm0        # tiny
    xorpd %xmm11, %xmm11        # 0.0
    
    # Tiny check: if any of rL, rR, pL, pR is in (0, tiny), set flux to 0
    ucomisd %xmm11, %xmm1       # rL > 0?
    jbe .Ltiny_rL_ok
    ucomisd %xmm1, %xmm0        # rL < tiny?
    jae .Ltiny_rL_ok
    jmp .Lset_zero_flux
    
.Ltiny_rL_ok:
    ucomisd %xmm11, %xmm4       # rR > 0?
    jbe .Ltiny_rR_ok
    ucomisd %xmm4, %xmm0        # rR < tiny?
    jae .Ltiny_rR_ok
    jmp .Lset_zero_flux
    
.Ltiny_rR_ok:
    ucomisd %xmm11, %xmm3       # pL > 0?
    jbe .Ltiny_pL_ok
    ucomisd %xmm3, %xmm0        # pL < tiny?
    jae .Ltiny_pL_ok
    jmp .Lset_zero_flux
    
.Ltiny_pL_ok:
    ucomisd %xmm11, %xmm10      # pR > 0?
    jbe .Ltiny_pR_ok
    ucomisd %xmm10, %xmm0       # pR < tiny?
    jae .Ltiny_pR_ok
    jmp .Lset_zero_flux
    
.Ltiny_pR_ok:
    # Compute sound speeds: cL = sqrt(gammaL * pL / rL)
    movsd %xmm15, %xmm0
    mulsd %xmm3, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 16(%rsp)       # save cL
    
    # cR = sqrt(gammaR * pR / rR)
    movsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 24(%rsp)       # save cR
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm2, %xmm0
    subsd 16(%rsp), %xmm0       # uL - cL
    movsd %xmm5, %xmm11
    subsd 24(%rsp), %xmm11      # uR - cR
    ucomisd %xmm11, %xmm0
    jbe .LSL_is_min
    movsd %xmm11, %xmm0
.LSL_is_min:
    movsd %xmm0, 32(%rsp)       # save SL
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm2, %xmm0
    addsd 16(%rsp), %xmm0       # uL + cL
    movsd %xmm5, %xmm11
    addsd 24(%rsp), %xmm11      # uR + cR
    ucomisd %xmm11, %xmm0
    jae .LSR_is_max
    movsd %xmm11, %xmm0
.LSR_is_max:
    movsd %xmm0, 40(%rsp)       # save SR
    
    # Compute u2L = uL^2 + vL^2 + wL^2
    movsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm14, %xmm11
    mulsd %xmm14, %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm13, %xmm11
    mulsd %xmm13, %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm0, 48(%rsp)
    
    # Compute u2R = uR^2 + vR^2 + wR^2
    movsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm7, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm6, %xmm11
    mulsd %xmm6, %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm0, 56(%rsp)
    
    # Build UL array: UL[0..4]
    movsd %xmm1, 64(%rsp)       # UL[0] = rL
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 72(%rsp)       # UL[1] = rL * uL
    movsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, 80(%rsp)       # UL[2] = rL * vL
    movsd %xmm1, %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 88(%rsp)       # UL[3] = rL * wL
    movsd .LC_half(%rip), %xmm0
    mulsd %xmm1, %xmm0
    mulsd 48(%rsp), %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 96(%rsp)       # UL[4]
    
    # Build UR array: UR[0..4]
    movsd %xmm4, 104(%rsp)      # UR[0] = rR
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 112(%rsp)      # UR[1] = rR * uR
    movsd %xmm4, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 120(%rsp)      # UR[2] = rR * vR
    movsd %xmm4, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, 128(%rsp)      # UR[3] = rR * wR
    movsd .LC_half(%rip), %xmm0
    mulsd %xmm4, %xmm0
    mulsd 56(%rsp), %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, 136(%rsp)      # UR[4]
    
    # Build FL array: FL[0] = rL*uL, FL[1] = rL*uL^2 + pL, FL[2..4]
    movsd 72(%rsp), %xmm0       # rL * uL
    movsd %xmm0, 144(%rsp)      # FL[0]
    movsd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm3, %xmm11
    movsd %xmm11, 152(%rsp)     # FL[1]
    movsd %xmm0, %xmm11
    mulsd %xmm14, %xmm11
    movsd %xmm11, 160(%rsp)     # FL[2]
    movsd %xmm0, %xmm11
    mulsd %xmm13, %xmm11
    movsd %xmm11, 168(%rsp)     # FL[3]
    movsd 96(%rsp), %xmm0
    addsd %xmm3, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 176(%rsp)      # FL[4]
    
    # Build FR array
    movsd 112(%rsp), %xmm0      # rR * uR
    movsd %xmm0, 184(%rsp)      # FR[0]
    movsd %xmm0, %xmm11
    mulsd %xmm5, %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm11, 192(%rsp)     # FR[1]
    movsd %xmm0, %xmm11
    mulsd %xmm7, %xmm11
    movsd %xmm11, 200(%rsp)     # FR[2]
    movsd %xmm0, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm11, 208(%rsp)     # FR[3]
    movsd 136(%rsp), %xmm0
    addsd %xmm10, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 216(%rsp)      # FR[4]
    
    # Hybrid check
    cmp $0, %rbx
    je .Lno_hybrid
    
    mov %r10, %rax
    mov (%r15, %rax, 8), %rcx   # shock[f]
    test %rcx, %rcx
    jnz .Lhybrid_shock
    
    mov 8(%r15, %rax), %rcx     # shock[f+1]
    test %rcx, %rcx
    jz .Lno_hybrid
    
.Lhybrid_shock:
    movsd 32(%rsp), %xmm0       # SL
    xorpd %xmm11, %xmm11
    ucomisd %xmm11, %xmm0
    ja .Lhybrid_use_L
    
    movsd 40(%rsp), %xmm0       # SR
    ucomisd %xmm0, %xmm11
    ja .Lhybrid_use_R
    
    # HLLC formula: F = (SR*FL - SL*FR + SL*SR*(UR-UL)) / (SR-SL)
    movsd 40(%rsp), %xmm0
    subsd 32(%rsp), %xmm0       # SR - SL
    
    # For each component v:
    movsd 144(%rsp), %xmm11     # FL[0]
    mulsd 40(%rsp), %xmm11
    movsd 184(%rsp), %xmm12
    mulsd 32(%rsp), %xmm12
    subsd %xmm12, %xmm11
    movsd 104(%rsp), %xmm12
    subsd 64(%rsp), %xmm12      # UR[0] - UL[0]
    movsd 32(%rsp), %xmm13
    mulsd 40(%rsp), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm11
    divsd %xmm0, %xmm11
    movsd %xmm11, 0(%r11)
    
    movsd 152(%rsp), %xmm11     # FL[1]
    mulsd 40(%rsp), %xmm11
    movsd 192(%rsp), %xmm12
    mulsd 32(%rsp), %xmm12
    subsd %xmm12, %xmm11
    movsd 112(%rsp), %xmm12
    subsd 72(%rsp), %xmm12      # UR[1] - UL[1]
    movsd 32(%rsp), %xmm13
    mulsd 40(%rsp), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm11
    movsd 40(%rsp), %xmm12
    subsd 32(%rsp), %xmm12
    divsd %xmm12, %xmm11
    movsd %xmm11, 8(%r11)
    
    movsd 160(%rsp), %xmm11     # FL[2]
    mulsd 40(%rsp), %xmm11
    movsd 200(%rsp), %xmm12
    mulsd 32(%rsp), %xmm12
    subsd %xmm12, %xmm11
    movsd 120(%rsp), %xmm12
    subsd 80(%rsp), %xmm12      # UR[2] - UL[2]
    movsd 32(%rsp), %xmm13
    mulsd 40(%rsp), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm11
    movsd 40(%rsp), %xmm12
    subsd 32(%rsp), %xmm12
    divsd %xmm12, %xmm11
    movsd %xmm11, 16(%r11)
    
    movsd 168(%rsp), %xmm11     # FL[3]
    mulsd 40(%rsp), %xmm11
    movsd 208(%rsp), %xmm12
    mulsd 32(%rsp), %xmm12
    subsd %xmm12, %xmm11
    movsd 128(%rsp), %xmm12
    subsd 88(%rsp), %xmm12      # UR[3] - UL[3]
    movsd 32(%rsp), %xmm13
    mulsd 40(%rsp), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm11
    movsd 40(%rsp), %xmm12
    subsd 32(%rsp), %xmm12
    divsd %xmm12, %xmm11
    movsd %xmm11, 24(%r11)
    
    movsd 176(%rsp), %xmm11     # FL[4]
    mulsd 40(%rsp), %xmm11
    movsd 216(%rsp), %xmm12
    mulsd 32(%rsp), %xmm12
    subsd %xmm12, %xmm11
    movsd 136(%rsp), %xmm12
    subsd 96(%rsp), %xmm12      # UR[4] - UL[4]
    movsd 32(%rsp), %xmm13
    mulsd 40(%rsp), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm11
    movsd 40(%rsp), %xmm12
    subsd 32(%rsp), %xmm12
    divsd %xmm12, %xmm11
    movsd %xmm11, 32(%r11)
    
    jmp .Lnext_f
    
.Lhybrid_use_L:
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Lhybrid_use_R:
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Lno_hybrid:
    # if (SL >= 0) use FL
    movsd 32(%rsp), %xmm0       # SL
    xorpd %xmm11, %xmm11
    ucomisd %xmm11, %xmm0
    jb .Lcompute_star
    
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Lcompute_star:
    # Compute qs, ps, nL, dL, nR, dR
    movsd %xmm4, %xmm0
    movsd 40(%rsp), %xmm11
    subsd %xmm5, %xmm11
    mulsd %xmm11, %xmm0
    movsd %xmm1, %xmm11
    movsd 32(%rsp), %xmm12
    subsd %xmm2, %xmm12
    mulsd %xmm12, %xmm11
    subsd %xmm11, %xmm0
    addsd %xmm3, %xmm0
    subsd %xmm10, %xmm0         # qs numerator
    
    movsd %xmm4, %xmm11
    movsd 40(%rsp), %xmm12
    subsd %xmm5, %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm1, %xmm12
    movsd 32(%rsp), %xmm13
    subsd %xmm2, %xmm13
    mulsd %xmm13, %xmm12
    subsd %xmm12, %xmm11        # qs denominator
    
    divsd %xmm11, %xmm0
    movsd %xmm0, 224(%rsp)      # qs
    
    movsd 32(%rsp), %xmm11
    subsd %xmm2, %xmm11
    movsd %xmm11, 232(%rsp)     # nL
    
    movsd 32(%rsp), %xmm11
    subsd 224(%rsp), %xmm11
    movsd %xmm11, 240(%rsp)     # dL
    
    movsd 40(%rsp), %xmm11
    subsd %xmm5, %xmm11
    movsd %xmm11, 248(%rsp)     # nR
    
    movsd 40(%rsp), %xmm11
    subsd 224(%rsp), %xmm11
    movsd %xmm11, 256(%rsp)     # dR
    
    # ps = rL * nL * (qs - uL) + pL
    movsd %xmm1, %xmm0
    mulsd 232(%rsp), %xmm0
    movsd 224(%rsp), %xmm11
    subsd %xmm2, %xmm11
    mulsd %xmm11, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, 264(%rsp)      # ps
    
    # Check qs >= 0
    xorpd %xmm11, %xmm11
    movsd 224(%rsp), %xmm0
    ucomisd %xmm11, %xmm0
    jb .Lqs_negative
    
    # qs >= 0: left star state
    movsd 64(%rsp), %xmm0       # UL[0]
    movsd 232(%rsp), %xmm11
    divsd 240(%rsp), %xmm11
    mulsd %xmm11, %xmm0
    movsd %xmm0, 272(%rsp)      # US[0]
    
    movsd %xmm0, %xmm11
    movsd 224(%rsp), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, 280(%rsp)     # US[1]
    
    movsd 80(%rsp), %xmm0
    movsd 232(%rsp), %xmm11
    divsd 240(%rsp), %xmm11
    mulsd %xmm11, %xmm0
    movsd %xmm0, 288(%rsp)      # US[2]
    
    movsd 88(%rsp), %xmm0
    movsd 232(%rsp), %xmm11
    divsd 240(%rsp), %xmm11
    mulsd %xmm11, %xmm0
    movsd %xmm0, 296(%rsp)      # US[3]
    
    movsd 96(%rsp), %xmm0
    movsd 232(%rsp), %xmm11
    divsd 240(%rsp), %xmm11
    mulsd %xmm11, %xmm0
    movsd 264(%rsp), %xmm12
    movsd 224(%rsp), %xmm13
    mulsd %xmm13, %xmm12
    movsd 72(%rsp), %xmm13
    mulsd %xmm2, %xmm13
    subsd %xmm13, %xmm12
    divsd 240(%rsp), %xmm12
    addsd %xmm12, %xmm0
    movsd %xmm0, 304(%rsp)      # US[4]
    
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)      # S = SL
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)      # save FF = FL
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    jmp .Lwrite_hllc_flux
    
.Lqs_negative:
    movsd 40(%rsp), %xmm0
    ucomisd %xmm11, %xmm0
    jb .Luse_R_flux
    
    # SR >= 0: right star state
    movsd 104(%rsp), %xmm0
    movsd 248(%rsp), %xmm11
    divsd 256(%rsp), %xmm11
    mulsd %xmm11, %xmm0
    movsd %xmm0, 272(%rsp)      # US[0]
    
    movsd %xmm0, %xmm11
    movsd 224(%rsp), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, 280(%rsp)     # US[1]
    
    movsd 120(%rsp), %xmm0
    movsd 248(%rsp), %xmm11
    divsd 256(%rsp), %xmm11
    mulsd %xmm11, %xmm0
    movsd %xmm0, 288(%rsp)      # US[2]
    
    movsd 128(%rsp), %xmm0
    movsd 248(%rsp), %xmm11
    divsd 256(%rsp), %xmm11
    mulsd %xmm11, %xmm0
    movsd %xmm0, 296(%rsp)      # US[3]
    
    movsd 136(%rsp), %xmm0
    movsd 248(%rsp), %xmm11
    divsd 256(%rsp), %xmm11
    mulsd %xmm11, %xmm0
    movsd 264(%rsp), %xmm12
    movsd 224(%rsp), %xmm13
    mulsd %xmm13, %xmm12
    movsd 112(%rsp), %xmm13
    mulsd %xmm5, %xmm13
    subsd %xmm13, %xmm12
    divsd 256(%rsp), %xmm12
    addsd %xmm12, %xmm0
    movsd %xmm0, 304(%rsp)      # US[4]
    
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)      # S = SR
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    jmp .Lwrite_hllc_flux
    
.Luse_R_flux:
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Lwrite_hllc_flux:
    # F[v] = FF[v] + S * (US[v] - U[v])
    # Determine U based on which side we're on
    movsd 312(%rsp), %xmm0
    xorpd %xmm11, %xmm11
    ucomisd 32(%rsp), %xmm0
    je .Luse_left_U
    ja .Luse_left_U
    jmp .Luse_right_U
    
.Luse_left_U:
    # Use UL
    movsd 272(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    addsd 160(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    
    movsd 280(%rsp), %xmm0
    subsd 72(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    addsd 168(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    
    movsd 288(%rsp), %xmm0
    subsd 80(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    addsd 176(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    
    movsd 296(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    addsd 184(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    
    movsd 304(%rsp), %xmm0
    subsd 96(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    addsd 192(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    
    jmp .Lnext_f
    
.Luse_right_U:
    # Use UR
    movsd 272(%rsp), %xmm0
    subsd 104(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    addsd 160(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    
    movsd 280(%rsp), %xmm0
    subsd 112(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    addsd 168(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    
    movsd 288(%rsp), %xmm0
    subsd 120(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    addsd 176(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    
    movsd 296(%rsp), %xmm0
    subsd 128(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    addsd 184(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    
    movsd 304(%rsp), %xmm0
    subsd 136(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    addsd 192(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    
    jmp .Lnext_f
    
.Lset_zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
    
.Lnext_f:
    inc %r10d
    
.Lfor_cond:
    cmp %r12d, %r10d
    jle .Lfor_body
    
.Lfor_f_end:
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
