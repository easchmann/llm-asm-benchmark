.section .rodata
.align 8
.LC_half: .double 0.5

.section .text
.globl spark_riemann

spark_riemann:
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
    mov %r9, 0(%rsp)            # flux
    movsd %xmm0, 8(%rsp)        # tiny
    
    xor %r10d, %r10d            # f = 0
    jmp .Lfor_cond
    
.Lfor_body:
    # L = qp + 7*8*f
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
    mov 0(%rsp), %r11
    lea (%r11, %rax), %r11
    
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
    
    movsd 8(%rsp), %xmm0        # tiny
    xorpd %xmm11, %xmm11        # 0.0
    
    # Tiny check: if any of rL, rR, pL, pR is in (0, tiny), set flux to 0
    # Check rL: 0 < rL < tiny
    ucomisd %xmm11, %xmm1       # rL > 0?
    jbe .Ltiny_rL_ok
    ucomisd %xmm1, %xmm0        # rL < tiny?
    jae .Ltiny_rL_ok
    jmp .Lset_zero_flux
    
.Ltiny_rL_ok:
    # Check rR: 0 < rR < tiny
    ucomisd %xmm11, %xmm4
    jbe .Ltiny_rR_ok
    ucomisd %xmm4, %xmm0
    jae .Ltiny_rR_ok
    jmp .Lset_zero_flux
    
.Ltiny_rR_ok:
    # Check pL: 0 < pL < tiny
    ucomisd %xmm11, %xmm3
    jbe .Ltiny_pL_ok
    ucomisd %xmm3, %xmm0
    jae .Ltiny_pL_ok
    jmp .Lset_zero_flux
    
.Ltiny_pL_ok:
    # Check pR: 0 < pR < tiny
    ucomisd %xmm11, %xmm10
    jbe .Ltiny_pR_ok
    ucomisd %xmm10, %xmm0
    jae .Ltiny_pR_ok
    jmp .Lset_zero_flux
    
.Ltiny_pR_ok:
    # Compute sound speeds
    movsd %xmm15, %xmm_cL       # use xmm15 for cL
    mulsd %xmm3, %xmm_cL
    divsd %xmm1, %xmm_cL
    sqrtsd %xmm_cL, %xmm_cL
    movsd %xmm_cL, 16(%rsp)     # save cL
    
    movsd %xmm9, %xmm_cR        # use xmm9 for cR (will reuse later)
    mulsd %xmm10, %xmm_cR
    divsd %xmm4, %xmm_cR
    sqrtsd %xmm_cR, %xmm_cR
    movsd %xmm_cR, 24(%rsp)     # save cR
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm2, %xmm_SL
    subsd 16(%rsp), %xmm_SL
    movsd %xmm5, %xmm_SR
    subsd 24(%rsp), %xmm_SR
    ucomisd %xmm_SR, %xmm_SL
    jbe .LSL_is_min
    movsd %xmm_SR, %xmm_SL
.LSL_is_min:
    movsd %xmm_SL, 32(%rsp)     # SL
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm2, %xmm_SR
    addsd 16(%rsp), %xmm_SR
    movsd %xmm5, %xmm_temp
    addsd 24(%rsp), %xmm_temp
    ucomisd %xmm_temp, %xmm_SR
    jae .LSR_is_max
    movsd %xmm_temp, %xmm_SR
.LSR_is_max:
    movsd %xmm_SR, 40(%rsp)     # SR
    
    # Compute u2L and u2R
    movsd %xmm2, %xmm_u2L
    mulsd %xmm2, %xmm_u2L
    movsd %xmm14, %xmm_temp
    mulsd %xmm14, %xmm_temp
    addsd %xmm_temp, %xmm_u2L
    movsd %xmm13, %xmm_temp
    mulsd %xmm13, %xmm_temp
    addsd %xmm_temp, %xmm_u2L
    movsd %xmm_u2L, 48(%rsp)
    
    movsd %xmm5, %xmm_u2R
    mulsd %xmm5, %xmm_u2R
    movsd %xmm7, %xmm_temp
    mulsd %xmm7, %xmm_temp
    addsd %xmm_temp, %xmm_u2R
    movsd %xmm6, %xmm_temp
    mulsd %xmm6, %xmm_temp
    addsd %xmm_temp, %xmm_u2R
    movsd %xmm_u2R, 56(%rsp)
    
    # Build UL, UR, FL, FR
    movsd %xmm1, 64(%rsp)       # UL[0]
    movsd %xmm1, %xmm_temp
    mulsd %xmm2, %xmm_temp
    movsd %xmm_temp, 72(%rsp)   # UL[1]
    movsd %xmm1, %xmm_temp
    mulsd %xmm14, %xmm_temp
    movsd %xmm_temp, 80(%rsp)   # UL[2]
    movsd %xmm1, %xmm_temp
    mulsd %xmm13, %xmm_temp
    movsd %xmm_temp, 88(%rsp)   # UL[3]
    movsd .LC_half(%rip), %xmm_temp
    mulsd %xmm1, %xmm_temp
    mulsd 48(%rsp), %xmm_temp
    addsd %xmm12, %xmm_temp
    movsd %xmm_temp, 96(%rsp)   # UL[4]
    
    movsd %xmm4, 104(%rsp)      # UR[0]
    movsd %xmm4, %xmm_temp
    mulsd %xmm5, %xmm_temp
    movsd %xmm_temp, 112(%rsp)  # UR[1]
    movsd %xmm4, %xmm_temp
    mulsd %xmm7, %xmm_temp
    movsd %xmm_temp, 120(%rsp)  # UR[2]
    movsd %xmm4, %xmm_temp
    mulsd %xmm6, %xmm_temp
    movsd %xmm_temp, 128(%rsp)  # UR[3]
    movsd .LC_half(%rip), %xmm_temp
    mulsd %xmm4, %xmm_temp
    mulsd 56(%rsp), %xmm_temp
    addsd %xmm8, %xmm_temp
    movsd %xmm_temp, 136(%rsp)  # UR[4]
    
    # FL
    movsd 72(%rsp), %xmm_temp   # rL*uL
    movsd %xmm_temp, 144(%rsp)  # FL[0]
    movsd %xmm_temp, %xmm_FL1
    mulsd %xmm2, %xmm_FL1
    addsd %xmm3, %xmm_FL1
    movsd %xmm_FL1, 152(%rsp)   # FL[1]
    movsd %xmm_temp, %xmm_FL2
    mulsd %xmm14, %xmm_FL2
    movsd %xmm_FL2, 160(%rsp)   # FL[2]
    movsd %xmm_temp, %xmm_FL3
    mulsd %xmm13, %xmm_FL3
    movsd %xmm_FL3, 168(%rsp)   # FL[3]
    movsd 96(%rsp), %xmm_FL4
    addsd %xmm3, %xmm_FL4
    mulsd %xmm2, %xmm_FL4
    movsd %xmm_FL4, 176(%rsp)   # FL[4]
    
    # FR
    movsd 112(%rsp), %xmm_temp  # rR*uR
    movsd %xmm_temp, 184(%rsp)  # FR[0]
    movsd %xmm_temp, %xmm_FR1
    mulsd %xmm5, %xmm_FR1
    addsd %xmm10, %xmm_FR1
    movsd %xmm_FR1, 192(%rsp)   # FR[1]
    movsd %xmm_temp, %xmm_FR2
    mulsd %xmm7, %xmm_FR2
    movsd %xmm_FR2, 200(%rsp)   # FR[2]
    movsd %xmm_temp, %xmm_FR3
    mulsd %xmm6, %xmm_FR3
    movsd %xmm_FR3, 208(%rsp)   # FR[3]
    movsd 136(%rsp), %xmm_FR4
    addsd %xmm10, %xmm_FR4
    mulsd %xmm5, %xmm_FR4
    movsd %xmm_FR4, 216(%rsp)   # FR[4]
    
    # Hybrid check
    cmp $0, %rbx
    je .Lno_hybrid
    
    mov %r10, %rax
    mov (%r15, %rax, 8), %rcx
    test %rcx, %rcx
    jnz .Lhybrid_shock
    
    mov %r10, %rax
    add $1, %rax
    mov (%r15, %rax, 8), %rcx
    test %rcx, %rcx
    jz .Lno_hybrid
    
.Lhybrid_shock:
    movsd 32(%rsp), %xmm0       # SL
    ucomisd %xmm11, %xmm0
    ja .Lhybrid_use_L
    
    movsd 40(%rsp), %xmm0       # SR
    ucomisd %xmm11, %xmm0
    jb .Lhybrid_use_R
    
    # HLLC formula
    movsd 40(%rsp), %xmm_SR
    movsd 32(%rsp), %xmm_SL
    subsd %xmm_SL, %xmm_SR     # SR - SL in xmm_SR
    
    movsd 144(%rsp), %xmm0
    movsd 40(%rsp), %xmm_temp
    mulsd %xmm0, %xmm_temp     # SR * FL[0]
    movsd 184(%rsp), %xmm_temp2
    movsd 32(%rsp), %xmm_SL_neg
    mulsd %xmm_temp2, %xmm_SL_neg  # SL * FR[0]
    subsd %xmm_SL_neg, %xmm_temp
    
    movsd 104(%rsp), %xmm_temp2
    subsd 64(%rsp), %xmm_temp2  # UR[0] - UL[0]
    movsd 32(%rsp), %xmm_temp3
    movsd 40(%rsp), %xmm_temp4
    mulsd %xmm_temp3, %xmm_temp4
    mulsd %xmm_temp2, %xmm_temp4
    addsd %xmm_temp4, %xmm_temp
    
    divsd %xmm_SR, %xmm_temp
    movsd %xmm_temp, 0(%r11)
    
    movsd 152(%rsp), %xmm0
    movsd 40(%rsp), %xmm_temp
    mulsd %xmm0, %xmm_temp
    movsd 192(%rsp), %xmm_temp2
    movsd 32(%rsp), %xmm_temp3
    mulsd %xmm_temp2, %xmm_temp3
    subsd %xmm_temp3, %xmm_temp
    
    movsd 112(%rsp), %xmm_temp2
    subsd 72(%rsp), %xmm_temp2
    movsd 32(%rsp), %xmm_temp3
    movsd 40(%rsp), %xmm_temp4
    mulsd %xmm_temp3, %xmm_temp4
    mulsd %xmm_temp2, %xmm_temp4
    addsd %xmm_temp4, %xmm_temp
    
    movsd 40(%rsp), %xmm_SR_val
    subsd 32(%rsp), %xmm_SR_val
    divsd %xmm_SR_val, %xmm_temp
    movsd %xmm_temp, 8(%r11)
    
    movsd 160(%rsp), %xmm0
    movsd 40(%rsp), %xmm_temp
    mulsd %xmm0, %xmm_temp
    movsd 200(%rsp), %xmm_temp2
    movsd 32(%rsp), %xmm_temp3
    mulsd %xmm_temp2, %xmm_temp3
    subsd %xmm_temp3, %xmm_temp
    
    movsd 120(%rsp), %xmm_temp2
    subsd 80(%rsp), %xmm_temp2
    movsd 32(%rsp), %xmm_temp3
    movsd 40(%rsp), %xmm_temp4
    mulsd %xmm_temp3, %xmm_temp4
    mulsd %xmm_temp2, %xmm_temp4
    addsd %xmm_temp4, %xmm_temp
    
    movsd 40(%rsp), %xmm_SR_val
    subsd 32(%rsp), %xmm_SR_val
    divsd %xmm_SR_val, %xmm_temp
    movsd %xmm_temp, 16(%r11)
    
    movsd 168(%rsp), %xmm0
    movsd 40(%rsp), %xmm_temp
    mulsd %xmm0, %xmm_temp
    movsd 208(%rsp), %xmm_temp2
    movsd 32(%rsp), %xmm_temp3
    mulsd %xmm_temp2, %xmm_temp3
    subsd %xmm_temp3, %xmm_temp
    
    movsd 128(%rsp), %xmm_temp2
    subsd 88(%rsp), %xmm_temp2
    movsd 32(%rsp), %xmm_temp3
    movsd 40(%rsp), %xmm_temp4
    mulsd %xmm_temp3, %xmm_temp4
    mulsd %xmm_temp2, %xmm_temp4
    addsd %xmm_temp4, %xmm_temp
    
    movsd 40(%rsp), %xmm_SR_val
    subsd 32(%rsp), %xmm_SR_val
    divsd %xmm_SR_val, %xmm_temp
    movsd %xmm_temp, 24(%r11)
    
    movsd 176(%rsp), %xmm0
    movsd 40(%rsp), %xmm_temp
    mulsd %xmm0, %xmm_temp
    movsd 216(%rsp), %xmm_temp2
    movsd 32(%rsp), %xmm_temp3
    mulsd %xmm_temp2, %xmm_temp3
    subsd %xmm_temp3, %xmm_temp
    
    movsd 136(%rsp), %xmm_temp2
    subsd 96(%rsp), %xmm_temp2
    movsd 32(%rsp), %xmm_temp3
    movsd 40(%rsp), %xmm_temp4
    mulsd %xmm_temp3, %xmm_temp4
    mulsd %xmm_temp2, %xmm_temp4
    addsd %xmm_temp4, %xmm_temp
    
    movsd 40(%rsp), %xmm_SR_val
    subsd 32(%rsp), %xmm_SR_val
    divsd %xmm_SR_val, %xmm_temp
    movsd %xmm_temp, 32(%r11)
    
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
    # Check if SL >= 0
    movsd 32(%rsp), %xmm0       # SL
    ucomisd %xmm11, %xmm0
    jb .Lcompute_star
    
    # SL >= 0, use FL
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
    # Compute qs
    movsd %xmm4, %xmm_qs_num
    movsd 40(%rsp), %xmm_temp
    subsd %xmm5, %xmm_temp
    mulsd %xmm_temp, %xmm_qs_num
    
    movsd %xmm1, %xmm_qs_temp
    movsd 32(%rsp), %xmm_temp
    subsd %xmm2, %xmm_temp
    mulsd %xmm_temp, %xmm_qs_temp
    
    subsd %xmm_qs_temp, %xmm_qs_num
    addsd %xmm3, %xmm_qs_num
    subsd %xmm10, %xmm_qs_num
    
    movsd %xmm4, %xmm_qs_den
    movsd 40(%rsp), %xmm_temp
    subsd %xmm5, %xmm_temp
    mulsd %xmm_temp, %xmm_qs_den
    
    movsd %xmm1, %xmm_temp
    movsd 32(%rsp), %xmm_temp2
    subsd %xmm2, %xmm_temp2
    mulsd %xmm_temp, %xmm_temp2
    
    subsd %xmm_temp2, %xmm_qs_den
    
    movsd %xmm_qs_num, %xmm_qs
    divsd %xmm_qs_den, %xmm_qs
    movsd %xmm_qs, 224(%rsp)
    
    # nL, dL, nR, dR
    movsd 32(%rsp), %xmm_nL
    subsd %xmm2, %xmm_nL
    movsd %xmm_nL, 232(%rsp)
    
    movsd 32(%rsp), %xmm_dL
    subsd %xmm_qs, %xmm_dL
    movsd %xmm_dL, 240(%rsp)
    
    movsd 40(%rsp), %xmm_nR
    subsd %xmm5, %xmm_nR
    movsd %xmm_nR, 248(%rsp)
    
    movsd 40(%rsp), %xmm_dR
    subsd %xmm_qs, %xmm_dR
    movsd %xmm_dR, 256(%rsp)
    
    # ps = rL * nL * (qs - uL) + pL
    movsd %xmm1, %xmm_ps
    mulsd 232(%rsp), %xmm_ps
    movsd %xmm_qs, %xmm_temp
    subsd %xmm2, %xmm_temp
    mulsd %xmm_temp, %xmm_ps
    addsd %xmm3, %xmm_ps
    movsd %xmm_ps, 264(%rsp)
    
    # Check qs >= 0
    ucomisd %xmm11, %xmm_qs
    jb .Lqs_negative
    
    # qs >= 0: left star state
    movsd 64(%rsp), %xmm0       # UL[0]
    movsd 232(%rsp), %xmm_temp
    divsd 240(%rsp), %xmm_temp
    mulsd %xmm_temp, %xmm0
    movsd %xmm0, 272(%rsp)      # US[0]
    
    movsd %xmm0, %xmm_temp
    mulsd %xmm_qs, %xmm_temp
    movsd %xmm_temp, 280(%rsp)  # US[1]
    
    movsd 80(%rsp), %xmm0
    movsd 232(%rsp), %xmm_temp
    divsd 240(%rsp), %xmm_temp
    mulsd %xmm_temp, %xmm0
    movsd %xmm0, 288(%rsp)      # US[2]
    
    movsd 88(%rsp), %xmm0
    movsd 232(%rsp), %xmm_temp
    divsd 240(%rsp), %xmm_temp
    mulsd %xmm_temp, %xmm0
    movsd %xmm0, 296(%rsp)      # US[3]
    
    movsd 96(%rsp), %xmm0
    movsd 232(%rsp), %xmm_temp
    divsd 240(%rsp), %xmm_temp
    mulsd %xmm_temp, %xmm0
    movsd %xmm_ps, %xmm_temp
    mulsd %xmm_qs, %xmm_temp
    movsd 144(%rsp), %xmm_temp2
    mulsd %xmm2, %xmm_temp2
    subsd %xmm_temp2, %xmm_temp
    divsd 240(%rsp), %xmm_temp
    addsd %xmm_temp, %xmm0
    movsd %xmm0, 304(%rsp)      # US[4]
    
    movsd 32(%rsp), %xmm_S
    movsd 144(%rsp), %xmm_FF0
    movsd 152(%rsp), %xmm_FF1
    movsd 160(%rsp), %xmm_FF2
    movsd 168(%rsp), %xmm_FF3
    movsd 176(%rsp), %xmm_FF4
    
    jmp .Lwrite_hllc_flux
    
.Lqs_negative:
    # Check SR >= 0
    movsd 40(%rsp), %xmm0
    ucomisd %xmm11, %xmm0
    jb .Luse_R_flux
    
    # SR >= 0: right star state
    movsd 104(%rsp), %xmm0
    movsd 248(%rsp), %xmm_temp
    divsd 256(%rsp), %xmm_temp
    mulsd %xmm_temp, %xmm0
    movsd %xmm0, 272(%rsp)      # US[0]
    
    movsd %xmm0, %xmm_temp
    mulsd %xmm_qs, %xmm_temp
    movsd %xmm_temp, 280(%rsp)  # US[1]
    
    movsd 120(%rsp), %xmm0
    movsd 248(%rsp), %xmm_temp
    divsd 256(%rsp), %xmm_temp
    mulsd %xmm_temp, %xmm0
    movsd %xmm0, 288(%rsp)      # US[2]
    
    movsd 128(%rsp), %xmm0
    movsd 248(%rsp), %xmm_temp
    divsd 256(%rsp), %xmm_temp
    mulsd %xmm_temp, %xmm0
    movsd %xmm0, 296(%rsp)      # US[3]
    
    movsd 136(%rsp), %xmm0
    movsd 248(%rsp), %xmm_temp
    divsd 256(%rsp), %xmm_temp
    mulsd %xmm_temp, %xmm0
    movsd %xmm_ps, %xmm_temp
    mulsd %xmm_qs, %xmm_temp
    movsd 184(%rsp), %xmm_temp2
    mulsd %xmm5, %xmm_temp2
    subsd %xmm_temp2, %xmm_temp
    divsd 256(%rsp), %xmm_temp
    addsd %xmm_temp, %xmm0
    movsd %xmm0, 304(%rsp)      # US[4]
    
    movsd 40(%rsp), %xmm_S
    movsd 184(%rsp), %xmm_FF0
    movsd 192(%rsp), %xmm_FF1
    movsd 200(%rsp), %xmm_FF2
    movsd 208(%rsp), %xmm_FF3
    movsd 216(%rsp), %xmm_FF4
    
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
    movsd %xmm_S, %xmm_S_val
    movsd 272(%rsp), %xmm0
    movsd 64(%rsp), %xmm_U0
    ucomisd %xmm_S_val, 32(%rsp)
    jb .Luse_UL
    movsd 104(%rsp), %xmm_U0
.Luse_UL:
    
    subsd %xmm_U0, %xmm0
    mulsd %xmm_S_val, %xmm0
    addsd %xmm_FF0, %xmm0
    movsd %xmm0, 0(%r11)
    
    movsd 280(%rsp), %xmm0
    movsd 72(%rsp), %xmm_U1
    ucomisd %xmm_S_val, 32(%rsp)
    jb .Luse_UL_1
    movsd 112(%rsp), %xmm_U1
.Luse_UL_1:
    subsd %xmm_U1, %xmm0
    mulsd %xmm_S_val, %xmm0
    addsd %xmm_FF1, %xmm0
    movsd %xmm0, 8(%r11)
    
    movsd 288(%rsp), %xmm0
    movsd 80(%rsp), %xmm_U2
    ucomisd %xmm_S_val, 32(%rsp)
    jb .Luse_UL_2
    movsd 120(%rsp), %xmm_U2
.Luse_UL_2:
    subsd %xmm_U2, %xmm0
    mulsd %xmm_S_val, %xmm0
    addsd %xmm_FF2, %xmm0
    movsd %xmm0, 16(%r11)
    
    movsd 296(%rsp), %xmm0
    movsd 88(%rsp), %xmm_U3
    ucomisd %xmm_S_val, 32(%rsp)
    jb .Luse_UL_3
    movsd 128(%rsp), %xmm_U3
.Luse_UL_3:
    subsd %xmm_U3, %xmm0
    mulsd %xmm_S_val, %xmm0
    addsd %xmm_FF3, %xmm0
    movsd %xmm0, 24(%r11)
    
    movsd 304(%rsp), %xmm0
    movsd 96(%rsp), %xmm_U4
    ucomisd %xmm_S_val, 32(%rsp)
    jb .Luse_UL_4
    movsd 136(%rsp), %xmm_U4
.Luse_UL_4:
    subsd %xmm_U4, %xmm0
    mulsd %xmm_S_val, %xmm0
    addsd %xmm_FF4, %xmm0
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
