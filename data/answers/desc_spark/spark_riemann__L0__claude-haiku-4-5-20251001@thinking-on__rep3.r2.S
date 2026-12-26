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
    
    # Save parameters
    mov %rdi, %r12              # n
    mov %rsi, %r13              # qm
    mov %rdx, %r14              # qp
    mov %rcx, %r15              # shock
    mov %r8, %rbx               # hybrid
    mov %r9, 0(%rsp)            # flux
    movsd %xmm0, 8(%rsp)        # tiny
    
    xor %r10d, %r10d            # f = 0
    jmp .Lfor_f_cond
    
.Lfor_f_body:
    # Calculate pointers: L=qp+7*f*8, R=qm+7*(f+1)*8, F=flux+5*f*8
    mov %r10, %rax
    imul $56, %rax              # 56 = 7*8
    lea (%r14, %rax), %r8       # L
    
    lea 56(%r8), %r9            # R = L + 56
    
    mov %r10, %rax
    imul $40, %rax              # 40 = 5*8
    mov 0(%rsp), %r11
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
    
    movsd 8(%rsp), %xmm0        # tiny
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
    
    # Compute wave speeds SL = min(uL-cL, uR-cR)
    movsd %xmm2, %xmm15         # uL
    subsd %xmm8, %xmm15         # uL - cL
    movsd %xmm5, %xmm0          # uR
    subsd %xmm9, %xmm0          # uR - cR
    ucomisd %xmm0, %xmm15
    jbe .Lkeep_uL_minus_cL
    movsd %xmm0, %xmm15
.Lkeep_uL_minus_cL:
    movsd %xmm15, 16(%rsp)      # SL
    
    # Compute SR = max(uL+cL, uR+cR)
    movsd %xmm2, %xmm15         # uL
    addsd %xmm8, %xmm15         # uL + cL
    movsd %xmm5, %xmm0          # uR
    addsd %xmm9, %xmm0          # uR + cR
    ucomisd %xmm0, %xmm15
    jae .Lkeep_uL_plus_cL
    movsd %xmm0, %xmm15
.Lkeep_uL_plus_cL:
    movsd %xmm15, 24(%rsp)      # SR
    
    # Calculate u2L, u2R
    movsd 8(%r8), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r8), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm0
    movsd 24(%r8), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 32(%rsp)       # u2L
    
    movsd 8(%r9), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r9), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm0
    movsd 24(%r9), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 40(%rsp)       # u2R
    
    # Build UL, UR, FL, FR arrays on stack
    movsd %xmm1, 48(%rsp)       # UL[0]
    movsd %xmm1, %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, 56(%rsp)       # UL[1]
    movsd %xmm1, %xmm0
    mulsd 16(%r8), %xmm0
    movsd %xmm0, 64(%rsp)       # UL[2]
    movsd %xmm1, %xmm0
    mulsd 24(%r8), %xmm0
    movsd %xmm0, 72(%rsp)       # UL[3]
    movsd .LC_half(%rip), %xmm0
    mulsd %xmm1, %xmm0
    mulsd 32(%rsp), %xmm0
    addsd 48(%r8), %xmm0
    movsd %xmm0, 80(%rsp)       # UL[4]
    
    movsd %xmm4, 88(%rsp)       # UR[0]
    movsd %xmm4, %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, 96(%rsp)       # UR[1]
    movsd %xmm4, %xmm0
    mulsd 16(%r9), %xmm0
    movsd %xmm0, 104(%rsp)      # UR[2]
    movsd %xmm4, %xmm0
    mulsd 24(%r9), %xmm0
    movsd %xmm0, 112(%rsp)      # UR[3]
    movsd .LC_half(%rip), %xmm0
    mulsd %xmm4, %xmm0
    mulsd 40(%rsp), %xmm0
    addsd 48(%r9), %xmm0
    movsd %xmm0, 120(%rsp)      # UR[4]
    
    # FL
    movsd 56(%rsp), %xmm0       # rL*uL
    movsd %xmm0, 128(%rsp)      # FL[0]
    movsd %xmm0, %xmm15
    mulsd 8(%r8), %xmm15
    addsd %xmm3, %xmm15
    movsd %xmm15, 136(%rsp)     # FL[1]
    movsd %xmm0, %xmm15
    mulsd 16(%r8), %xmm15
    movsd %xmm15, 144(%rsp)     # FL[2]
    movsd %xmm0, %xmm15
    mulsd 24(%r8), %xmm15
    movsd %xmm15, 152(%rsp)     # FL[3]
    movsd 80(%rsp), %xmm15
    addsd %xmm3, %xmm15
    mulsd 8(%r8), %xmm15
    movsd %xmm15, 160(%rsp)     # FL[4]
    
    # FR
    movsd 96(%rsp), %xmm0       # rR*uR
    movsd %xmm0, 168(%rsp)      # FR[0]
    movsd %xmm0, %xmm15
    mulsd 8(%r9), %xmm15
    addsd %xmm10, %xmm15
    movsd %xmm15, 176(%rsp)     # FR[1]
    movsd %xmm0, %xmm15
    mulsd 16(%r9), %xmm15
    movsd %xmm15, 184(%rsp)     # FR[2]
    movsd %xmm0, %xmm15
    mulsd 24(%r9), %xmm15
    movsd %xmm15, 192(%rsp)     # FR[3]
    movsd 120(%rsp), %xmm15
    addsd %xmm10, %xmm15
    mulsd 8(%r9), %xmm15
    movsd %xmm15, 200(%rsp)     # FR[4]
    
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
    movsd 16(%rsp), %xmm0       # SL
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm0
    ja .Lhybrid_use_L
    
    movsd 24(%rsp), %xmm0       # SR
    ucomisd %xmm15, %xmm0
    jb .Lhybrid_use_R
    
    # Hybrid HLLC
    movsd 24(%rsp), %xmm15      # SR
    subsd 16(%rsp), %xmm15      # SR - SL
    
    movsd 16(%rsp), %xmm0       # SL
    xorpd %xmm8, %xmm8
    subsd %xmm0, %xmm8          # -SL
    
    movsd 128(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 168(%rsp), %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm0
    
    movsd 88(%rsp), %xmm14
    subsd 48(%rsp), %xmm14
    mulsd 16(%rsp), %xmm14
    mulsd 24(%rsp), %xmm14
    addsd %xmm14, %xmm0
    
    divsd %xmm15, %xmm0
    movsd %xmm0, 0(%r11)
    
    movsd 136(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 176(%rsp), %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm0
    movsd 96(%rsp), %xmm14
    subsd 56(%rsp), %xmm14
    mulsd 16(%rsp), %xmm14
    mulsd 24(%rsp), %xmm14
    addsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 8(%r11)
    
    movsd 144(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 184(%rsp), %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm0
    movsd 104(%rsp), %xmm14
    subsd 64(%rsp), %xmm14
    mulsd 16(%rsp), %xmm14
    mulsd 24(%rsp), %xmm14
    addsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 16(%r11)
    
    movsd 152(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 192(%rsp), %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm0
    movsd 112(%rsp), %xmm14
    subsd 72(%rsp), %xmm14
    mulsd 16(%rsp), %xmm14
    mulsd 24(%rsp), %xmm14
    addsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 24(%r11)
    
    movsd 160(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 200(%rsp), %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm0
    movsd 120(%rsp), %xmm14
    subsd 80(%rsp), %xmm14
    mulsd 16(%rsp), %xmm14
    mulsd 24(%rsp), %xmm14
    addsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 32(%r11)
    
    jmp .Lnext_f
    
.Lhybrid_use_L:
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Lhybrid_use_R:
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Lno_hybrid:
    movsd 16(%rsp), %xmm0       # SL
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm0
    jae .Luse_L_flux
    
    # Compute qs
    movsd 96(%rsp), %xmm0       # UR[1]
    movsd 24(%rsp), %xmm14
    subsd 8(%r9), %xmm14        # SR - uR
    mulsd %xmm14, %xmm0
    
    movsd 56(%rsp), %xmm14      # UL[1]
    movsd 16(%rsp), %xmm8
    subsd 8(%r8), %xmm8         # SL - uL
    mulsd %xmm8, %xmm14
    
    subsd %xmm14, %xmm0
    
    movsd %xmm4, %xmm14
    movsd 24(%rsp), %xmm8
    subsd 8(%r9), %xmm8
    mulsd %xmm14, %xmm8
    
    movsd %xmm1, %xmm14
    movsd 16(%rsp), %xmm9
    subsd 8(%r8), %xmm9
    mulsd %xmm14, %xmm9
    
    subsd %xmm9, %xmm8
    addsd %xmm3, %xmm8
    subsd %xmm10, %xmm8
    
    divsd %xmm8, %xmm0
    movsd %xmm0, 208(%rsp)      # qs
    
    # nL = SL - uL, dL = SL - qs, nR = SR - uR, dR = SR - qs
    movsd 16(%rsp), %xmm0
    subsd 8(%r8), %xmm0
    movsd %xmm0, 216(%rsp)      # nL
    
    movsd 16(%rsp), %xmm0
    subsd 208(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)      # dL
    
    movsd 24(%rsp), %xmm0
    subsd 8(%r9), %xmm0
    movsd %xmm0, 232(%rsp)      # nR
    
    movsd 24(%rsp), %xmm0
    subsd 208(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)      # dR
    
    # ps = rL * nL * (qs - uL) + pL
    movsd %xmm1, %xmm0
    mulsd 216(%rsp), %xmm0
    movsd 208(%rsp), %xmm14
    subsd 8(%r8), %xmm14
    mulsd %xmm14, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, 248(%rsp)      # ps
    
    # Check qs
    movsd 208(%rsp), %xmm0
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm0
    jb .Lqs_negative
    
    # qs >= 0: use left star state
    movsd 48(%rsp), %xmm0
    movsd 216(%rsp), %xmm14
    divsd 224(%rsp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, 272(%rsp)      # US[0]
    
    movsd %xmm0, %xmm14
    mulsd 208(%rsp), %xmm14
    movsd %xmm14, 280(%rsp)     # US[1]
    
    movsd 64(%rsp), %xmm0
    movsd 216(%rsp), %xmm14
    divsd 224(%rsp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, 288(%rsp)      # US[2]
    
    movsd 72(%rsp), %xmm0
    movsd 216(%rsp), %xmm14
    divsd 224(%rsp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, 296(%rsp)      # US[3]
    
    movsd 80(%rsp), %xmm0
    movsd 216(%rsp), %xmm14
    divsd 224(%rsp), %xmm14
    mulsd %xmm14, %xmm0
    movsd 248(%rsp), %xmm14
    mulsd 208(%rsp), %xmm14
    movsd 128(%rsp), %xmm8
    mulsd 8(%r8), %xmm8
    subsd %xmm8, %xmm14
    divsd 224(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 304(%rsp)      # US[4]
    
    movsd 128(%rsp), %xmm0
    movsd 16(%rsp), %xmm14
    movsd 272(%rsp), %xmm8
    subsd 48(%rsp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 0(%r11)
    
    movsd 136(%rsp), %xmm0
    movsd 16(%rsp), %xmm14
    movsd 280(%rsp), %xmm8
    subsd 56(%rsp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 8(%r11)
    
    movsd 144(%rsp), %xmm0
    movsd 16(%rsp), %xmm14
    movsd 288(%rsp), %xmm8
    subsd 64(%rsp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 16(%r11)
    
    movsd 152(%rsp), %xmm0
    movsd 16(%rsp), %xmm14
    movsd 296(%rsp), %xmm8
    subsd 72(%rsp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 24(%r11)
    
    movsd 160(%rsp), %xmm0
    movsd 16(%rsp), %xmm14
    movsd 304(%rsp), %xmm8
    subsd 80(%rsp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 32(%r11)
    
    jmp .Lnext_f
    
.Lqs_negative:
    # qs < 0: check SR
    movsd 24(%rsp), %xmm0
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm0
    jb .Luse_R_flux
    
    # SR >= 0: use right star state
    movsd 88(%rsp), %xmm0
    movsd 232(%rsp), %xmm14
    divsd 240(%rsp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, 272(%rsp)      # US[0]
    
    movsd %xmm0, %xmm14
    mulsd 208(%rsp), %xmm14
    movsd %xmm14, 280(%rsp)     # US[1]
    
    movsd 104(%rsp), %xmm0
    movsd 232(%rsp), %xmm14
    divsd 240(%rsp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, 288(%rsp)      # US[2]
    
    movsd 112(%rsp), %xmm0
    movsd 232(%rsp), %xmm14
    divsd 240(%rsp), %xmm14
    mulsd %xmm14, %xmm0
    movsd %xmm0, 296(%rsp)      # US[3]
    
    movsd 120(%rsp), %xmm0
    movsd 232(%rsp), %xmm14
    divsd 240(%rsp), %xmm14
    mulsd %xmm14, %xmm0
    movsd 248(%rsp), %xmm14
    mulsd 208(%rsp), %xmm14
    movsd 168(%rsp), %xmm8
    mulsd 8(%r9), %xmm8
    subsd %xmm8, %xmm14
    divsd 240(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 304(%rsp)      # US[4]
    
    movsd 168(%rsp), %xmm0
    movsd 24(%rsp), %xmm14
    movsd 272(%rsp), %xmm8
    subsd 88(%rsp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 0(%r11)
    
    movsd 176(%rsp), %xmm0
    movsd 24(%rsp), %xmm14
    movsd 280(%rsp), %xmm8
    subsd 96(%rsp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 8(%r11)
    
    movsd 184(%rsp), %xmm0
    movsd 24(%rsp), %xmm14
    movsd 288(%rsp), %xmm8
    subsd 104(%rsp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 16(%r11)
    
    movsd 192(%rsp), %xmm0
    movsd 24(%rsp), %xmm14
    movsd 296(%rsp), %xmm8
    subsd 112(%rsp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 24(%r11)
    
    movsd 200(%rsp), %xmm0
    movsd 24(%rsp), %xmm14
    movsd 304(%rsp), %xmm8
    subsd 120(%rsp), %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 32(%r11)
    
    jmp .Lnext_f
    
.Luse_L_flux:
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lnext_f
    
.Luse_R_flux:
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 200(%rsp), %xmm0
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
    ret
