.globl spark_riemann
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    
    sub $256, %rsp
    
    movsd %xmm0, -8(%rbp)  # Save tiny
    
    xor %r10, %r10  # f = 0
    
.loop_faces:
    cmp %rdi, %r10  # Compare f with n (compute r10 - rdi)
    jg .end_loop    # If f > n, exit
    
    # L = qp + 7*f*8
    mov %r10, %rax
    imul $56, %rax
    lea (%rdx, %rax), %r11
    
    # R = qm + 7*(f+1)*8
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    lea (%rsi, %rax), %r12
    
    # F = flux + 5*f*8
    mov %r10, %rax
    imul $40, %rax
    lea (%r9, %rax), %r13
    
    # Load state variables
    movsd (%r11), %xmm1     # rL
    movsd 8(%r11), %xmm2    # uL
    movsd 32(%r11), %xmm3   # pL
    movsd (%r12), %xmm4     # rR
    movsd 8(%r12), %xmm5    # uR
    movsd 32(%r12), %xmm6   # pR
    
    # Check tiny condition
    movsd -8(%rbp), %xmm7   # tiny
    xorpd %xmm0, %xmm0
    
    xor %r14, %r14  # flag
    
    comisd %xmm7, %xmm1     # rL vs tiny
    jae .check_rR_t
    comisd %xmm0, %xmm1
    jna .check_rR_t
    mov $1, %r14
.check_rR_t:
    test %r14, %r14
    jnz .zero_flux
    
    comisd %xmm7, %xmm4     # rR vs tiny
    jae .check_pL_t
    comisd %xmm0, %xmm4
    jna .check_pL_t
    mov $1, %r14
.check_pL_t:
    test %r14, %r14
    jnz .zero_flux
    
    comisd %xmm7, %xmm3     # pL vs tiny
    jae .check_pR_t
    comisd %xmm0, %xmm3
    jna .check_pR_t
    mov $1, %r14
.check_pR_t:
    test %r14, %r14
    jnz .zero_flux
    
    comisd %xmm7, %xmm6     # pR vs tiny
    jae .calc_speeds
    comisd %xmm0, %xmm6
    jna .calc_speeds
    mov $1, %r14
.calc_speeds:
    test %r14, %r14
    jnz .zero_flux
    
    # Save state
    movsd %xmm1, 0(%rsp)    # rL
    movsd %xmm2, 8(%rsp)    # uL
    movsd %xmm3, 16(%rsp)   # pL
    movsd %xmm4, 24(%rsp)   # rR
    movsd %xmm5, 32(%rsp)   # uR
    movsd %xmm6, 40(%rsp)   # pR
    
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd 40(%r11), %xmm0
    mulsd %xmm3, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 48(%rsp)
    
    # cR = sqrt(R[GAMC] * pR / rR)
    movsd 40(%r12), %xmm0
    mulsd %xmm6, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 56(%rsp)
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm2, %xmm0
    subsd 48(%rsp), %xmm0
    movsd %xmm5, %xmm1
    movsd 56(%rsp), %xmm2
    subsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jbe .sl_taken
    movsd %xmm1, %xmm0
.sl_taken:
    movsd %xmm0, 64(%rsp)
    
    # SR = max(uL + cL, uR + cR)
    movsd 8(%rsp), %xmm0
    addsd 48(%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    addsd 56(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .sr_taken
    movsd %xmm1, %xmm0
.sr_taken:
    movsd %xmm0, 72(%rsp)
    
    # u2L
    movsd 8(%r11), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 80(%rsp)
    
    # u2R
    movsd 8(%r12), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r12), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r12), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 88(%rsp)
    
    # UL[0] = rL
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)
    # UL[1] = rL * uL
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 104(%rsp)
    # UL[2] = rL * vL_y
    movsd 0(%rsp), %xmm0
    mulsd 16(%r11), %xmm0
    movsd %xmm0, 112(%rsp)
    # UL[3] = rL * vL_z
    movsd 0(%rsp), %xmm0
    mulsd 24(%r11), %xmm0
    movsd %xmm0, 120(%rsp)
    # UL[4] = 0.5*rL*u2L + eL
    movsd 0(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd .LC0(%rip), %xmm0
    addsd 48(%r11), %xmm0
    movsd %xmm0, 128(%rsp)
    
    # UR[0] = rR
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 136(%rsp)
    # UR[1] = rR * uR
    movsd 24(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
    # UR[2] = rR * vR_y
    movsd 24(%rsp), %xmm0
    mulsd 16(%r12), %xmm0
    movsd %xmm0, 152(%rsp)
    # UR[3] = rR * vR_z
    movsd 24(%rsp), %xmm0
    mulsd 24(%r12), %xmm0
    movsd %xmm0, 160(%rsp)
    # UR[4] = 0.5*rR*u2R + eR
    movsd 24(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    mulsd .LC0(%rip), %xmm0
    addsd 48(%r12), %xmm0
    movsd %xmm0, 168(%rsp)
    
    # FL[0] = rL * uL
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    # FL[1] = FL[0] * uL + pL
    movsd 176(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 16(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    # FL[2] = FL[0] * vL_y
    movsd 176(%rsp), %xmm0
    mulsd 16(%r11), %xmm0
    movsd %xmm0, 192(%rsp)
    # FL[3] = FL[0] * vL_z
    movsd 176(%rsp), %xmm0
    mulsd 24(%r11), %xmm0
    movsd %xmm0, 200(%rsp)
    # FL[4] = (UL[4] + pL) * uL
    movsd 128(%rsp), %xmm0
    addsd 16(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    # FR[0] = rR * uR
    movsd 24(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    # FR[1] = FR[0] * uR + pR
    movsd 216(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    # FR[2] = FR[0] * vR_y
    movsd 216(%rsp), %xmm0
    mulsd 16(%r12), %xmm0
    movsd %xmm0, 232(%rsp)
    # FR[3] = FR[0] * vR_z
    movsd 216(%rsp), %xmm0
    mulsd 24(%r12), %xmm0
    movsd %xmm0, 240(%rsp)
    # FR[4] = (UR[4] + pR) * uR
    movsd 168(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    
    # Check hybrid
    test %r8, %r8
    jz .no_hybrid
    
    mov (%rcx, %r10, 8), %r14
    test %r14, %r14
    jnz .is_hybrid
    mov 8(%rcx, %r10, 8), %r14
    test %r14, %r14
    jz .no_hybrid
    
.is_hybrid:
    movsd 64(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .hybrid_FL
    
    movsd 72(%rsp), %xmm0   # SR
    comisd %xmm1, %xmm0
    jb .hybrid_FR
    
    # Hybrid HLLC interpolation
    movsd 72(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)   # SR-SL temp
    
    movsd 72(%rsp), %xmm7
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm7      # SR*SL
    
    xor %ecx, %ecx
.hybrid_hllc_loop:
    cmp $5, %ecx
    jge .next_face
    
    movsd 72(%rsp), %xmm0   # SR
    mulsd 176(%rsp, %rcx, 8), %xmm0
    movsd 64(%rsp), %xmm1   # SL
    mulsd 216(%rsp, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
    
    movsd 144(%rsp, %rcx, 8), %xmm1
    movsd 104(%rsp, %rcx, 8), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    
    divsd 96(%rsp), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .hybrid_hllc_loop
    
.hybrid_FL:
    xor %ecx, %ecx
.hybrid_FL_loop:
    cmp $5, %ecx
    jge .next_face
    movsd 176(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .hybrid_FL_loop
    
.hybrid_FR:
    xor %ecx, %ecx
.hybrid_FR_loop:
    cmp $5, %ecx
    jge .next_face
    movsd 216(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .hybrid_FR_loop
    
.no_hybrid:
    movsd 64(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .use_FL
    
    # HLLC solver
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    movsd 24(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd 72(%rsp), %xmm2
    subsd 32(%rsp), %xmm2
    mulsd %xmm2, %xmm0
    
    movsd 0(%rsp), %xmm2
    mulsd 8(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    subsd 8(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    addsd 16(%rsp), %xmm0
    subsd 40(%rsp), %xmm0
    
    movsd 24(%rsp), %xmm2
    movsd 72(%rsp), %xmm3
    subsd 32(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    movsd 0(%rsp), %xmm3
    movsd 64(%rsp), %xmm4
    subsd 8(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    divsd %xmm2, %xmm0
    movsd %xmm0, 96(%rsp)   # qs
    
    # nL = SL - uL, dL = SL - qs
    movsd 64(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    movsd %xmm0, 104(%rsp)  # nL
    
    movsd 64(%rsp), %xmm0
    subsd 96(%rsp), %xmm0
    movsd %xmm0, 112(%rsp)  # dL
    
    # nR = SR - uR, dR = SR - qs
    movsd 72(%rsp), %xmm0
    subsd 32(%rsp), %xmm0
    movsd %xmm0, 120(%rsp)  # nR
    
    movsd 72(%rsp), %xmm0
    subsd 96(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)  # dR
    
    # ps = rL*nL*(qs-uL) + pL
    movsd 0(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0
    movsd 96(%rsp), %xmm1
    subsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 16(%rsp), %xmm0
    movsd %xmm0, 136(%rsp)  # ps
    
    movsd 96(%rsp), %xmm0   # qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .qs_pos
    
    # qs < 0
    movsd 72(%rsp), %xmm0   # SR
    comisd %xmm1, %xmm0
    jb .use_FR
    
    # Use right state
    movsd 72(%rsp), %xmm0   # S = SR
    lea 216(%rsp), %r14     # FF pointer
    lea 144(%rsp), %r15     # U pointer for UR (offset by 8 since UR[0] at 136)
    
    # US[0] = UR[0] * nR / dR
    movsd 136(%rsp), %xmm1
    mulsd 120(%rsp), %xmm1
    divsd 128(%rsp), %xmm1
    movsd %xmm1, 144(%rsp)
    
    # US[1] = US[0] * qs
    mulsd 96(%rsp), %xmm1
    movsd %xmm1, 152(%rsp)
    
    # US[2] = UR[2] * nR / dR
    movsd 152(%rsp), %xmm1
    mulsd 120(%rsp), %xmm1
    divsd 128(%rsp), %xmm1
    movsd %xmm1, 160(%rsp)
    
    # US[3] = UR[3] * nR / dR
    movsd 160(%rsp), %xmm1
    mulsd 120(%rsp), %xmm1
    divsd 128(%rsp), %xmm1
    movsd %xmm1, 168(%rsp)
    
    # US[4] = UR[4]*nR/dR + (ps*qs - pR*uR)/dR
    movsd 168(%rsp), %xmm1
    mulsd 120(%rsp), %xmm1
    divsd 128(%rsp), %xmm1
    
    movsd 136(%rsp), %xmm2
    mulsd 96(%rsp), %xmm2
    movsd 40(%rsp), %xmm3
    mulsd 32(%rsp), %xmm3
    subsd %xmm3, %xmm2
    divsd 128(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 176(%rsp)
    
    jmp .compute_hllc_flux
    
.qs_pos:
    # Use left state
    movsd 64(%rsp), %xmm0   # S = SL
    lea 176(%rsp), %r14     # FF pointer
    lea 104(%rsp), %r15     # U pointer for UL
    
    # US[0] = UL[0] * nL / dL
    movsd 96(%rsp), %xmm1
    mulsd 104(%rsp), %xmm1
    divsd 112(%rsp), %xmm1
    movsd %xmm1, 144(%rsp)
    
    # US[1] = US[0] * qs
    mulsd 96(%rsp), %xmm1
    movsd %xmm1, 152(%rsp)
    
    # US[2] = UL[2] * nL / dL
    movsd 112(%rsp), %xmm1
    mulsd 104(%rsp), %xmm1
    divsd 112(%rsp), %xmm1
    movsd %xmm1, 160(%rsp)
    
    # US[3] = UL[3] * nL / dL
    movsd 120(%rsp), %xmm1
    mulsd 104(%rsp), %xmm1
    divsd 112(%rsp), %xmm1
    movsd %xmm1, 168(%rsp)
    
    # US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL
    movsd 128(%rsp), %xmm1
    mulsd 104(%rsp), %xmm1
    divsd 112(%rsp), %xmm1
    
    movsd 136(%rsp), %xmm2
    mulsd 96(%rsp), %xmm2
    movsd 16(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    divsd 112(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 176(%rsp)
    
.compute_hllc_flux:
    xor %ecx, %ecx
.hllc_flux_loop:
    cmp $5, %ecx
    jge .next_face
    
    movsd 144(%rsp, %rcx, 8), %xmm1
    movsd (%r15, %rcx, 8), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm1, %xmm2
    
    movsd %xmm2, (%r13, %rcx, 8)
    inc %ecx
    jmp .hllc_flux_loop
    
.use_FL:
    xor %ecx, %ecx
.use_FL_loop:
    cmp $5, %ecx
    jge .next_face
    movsd 176(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .use_FL_loop
    
.use_FR:
    xor %ecx, %ecx
.use_FR_loop:
    cmp $5, %ecx
    jge .next_face
    movsd 216(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .use_FR_loop
    
.zero_flux:
    xorpd %xmm0, %xmm0
    xor %ecx, %ecx
.zero_loop:
    cmp $5, %ecx
    jge .next_face
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .zero_loop
    
.next_face:
    inc %r10
    jmp .loop_faces
    
.end_loop:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.LC0:
    .double 0.5
