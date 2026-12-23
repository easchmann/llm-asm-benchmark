.globl spark_riemann
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
    
    sub $384, %rsp
    
    movsd %xmm0, -8(%rbp)  # Save tiny
    
    xor %r10, %r10  # f = 0
    
.loop_faces:
    cmp %r10, %rdi
    jg .end_loop
    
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
    
    # Load values
    movsd (%r11), %xmm1    # rL
    movsd 8(%r11), %xmm2   # uL
    movsd 32(%r11), %xmm3  # pL
    movsd (%r12), %xmm4    # rR
    movsd 8(%r12), %xmm5   # uR
    movsd 32(%r12), %xmm6  # pR
    
    # Check tiny condition
    movsd -8(%rbp), %xmm7  # tiny
    xorpd %xmm0, %xmm0
    
    xor %r14, %r14  # flag = 0
    
    # Check rL: (rL < tiny && rL > 0)
    comisd %xmm7, %xmm1
    jae .check_rR
    comisd %xmm0, %xmm1
    jna .check_rR
    mov $1, %r14
.check_rR:
    cmp $1, %r14
    je .zero_flux
    
    # Check rR
    comisd %xmm7, %xmm4
    jae .check_pL
    comisd %xmm0, %xmm4
    jna .check_pL
    mov $1, %r14
.check_pL:
    cmp $1, %r14
    je .zero_flux
    
    # Check pL
    comisd %xmm7, %xmm3
    jae .check_pR
    comisd %xmm0, %xmm3
    jna .check_pR
    mov $1, %r14
.check_pR:
    cmp $1, %r14
    je .zero_flux
    
    # Check pR
    comisd %xmm7, %xmm6
    jae .compute_speeds
    comisd %xmm0, %xmm6
    jna .compute_speeds
    mov $1, %r14
.compute_speeds:
    cmp $1, %r14
    je .zero_flux
    
    # Store L and R values
    movsd %xmm1, 0(%rsp)   # rL
    movsd %xmm2, 8(%rsp)   # uL
    movsd %xmm3, 16(%rsp)  # pL
    movsd %xmm4, 24(%rsp)  # rR
    movsd %xmm5, 32(%rsp)  # uR
    movsd %xmm6, 40(%rsp)  # pR
    
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd 40(%r11), %xmm0  # L[GAMC]
    mulsd %xmm3, %xmm0     # * pL
    divsd %xmm1, %xmm0     # / rL
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 48(%rsp)  # cL
    
    # cR = sqrt(R[GAMC] * pR / rR)
    movsd 40(%r12), %xmm0  # R[GAMC]
    mulsd %xmm6, %xmm0     # * pR
    divsd %xmm4, %xmm0     # / rR
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 56(%rsp)  # cR
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm2, %xmm0     # uL
    movsd 48(%rsp), %xmm7  # cL
    subsd %xmm7, %xmm0     # uL - cL
    
    movsd %xmm5, %xmm7     # uR
    movsd 56(%rsp), %xmm8  # cR
    subsd %xmm8, %xmm7     # uR - cR
    
    comisd %xmm7, %xmm0
    jbe .SL_ok
    movsd %xmm7, %xmm0
.SL_ok:
    movsd %xmm0, 64(%rsp)  # SL
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm2, %xmm0     # uL
    movsd 48(%rsp), %xmm7  # cL
    addsd %xmm7, %xmm0     # uL + cL
    
    movsd %xmm5, %xmm7     # uR
    movsd 56(%rsp), %xmm8  # cR
    addsd %xmm8, %xmm7     # uR + cR
    
    comisd %xmm7, %xmm0
    jae .SR_ok
    movsd %xmm7, %xmm0
.SR_ok:
    movsd %xmm0, 72(%rsp)  # SR
    
    # u2L = L[VELX]^2 + L[VELY]^2 + L[VELZ]^2
    movsd 8(%r11), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r11), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm0
    movsd 24(%r11), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm0
    movsd %xmm0, 80(%rsp)  # u2L
    
    # u2R = R[VELX]^2 + R[VELY]^2 + R[VELZ]^2
    movsd 8(%r12), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r12), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm0
    movsd 24(%r12), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm0
    movsd %xmm0, 88(%rsp)  # u2R
    
    # UL[0] = rL
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)
    
    # UL[1] = rL * uL
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 104(%rsp)
    
    # UL[2] = rL * L[VELY]
    movsd 0(%rsp), %xmm0
    mulsd 16(%r11), %xmm0
    movsd %xmm0, 112(%rsp)
    
    # UL[3] = rL * L[VELZ]
    movsd 0(%rsp), %xmm0
    mulsd 24(%r11), %xmm0
    movsd %xmm0, 120(%rsp)
    
    # UL[4] = 0.5 * rL * u2L + L[RHOE]
    movsd 0(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd .LC0(%rip), %xmm7
    mulsd %xmm7, %xmm0
    movsd 48(%r11), %xmm7
    addsd %xmm7, %xmm0
    movsd %xmm0, 128(%rsp)
    
    # UR[0] = rR
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 136(%rsp)
    
    # UR[1] = rR * uR
    movsd 24(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
    
    # UR[2] = rR * R[VELY]
    movsd 24(%rsp), %xmm0
    mulsd 16(%r12), %xmm0
    movsd %xmm0, 152(%rsp)
    
    # UR[3] = rR * R[VELZ]
    movsd 24(%rsp), %xmm0
    mulsd 24(%r12), %xmm0
    movsd %xmm0, 160(%rsp)
    
    # UR[4] = 0.5 * rR * u2R + R[RHOE]
    movsd 24(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd .LC0(%rip), %xmm7
    mulsd %xmm7, %xmm0
    movsd 48(%r12), %xmm7
    addsd %xmm7, %xmm0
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
    
    # FL[2] = FL[0] * L[VELY]
    movsd 176(%rsp), %xmm0
    mulsd 16(%r11), %xmm0
    movsd %xmm0, 192(%rsp)
    
    # FL[3] = FL[0] * L[VELZ]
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
    
    # FR[2] = FR[0] * R[VELY]
    movsd 216(%rsp), %xmm0
    mulsd 16(%r12), %xmm0
    movsd %xmm0, 232(%rsp)
    
    # FR[3] = FR[0] * R[VELZ]
    movsd 216(%rsp), %xmm0
    mulsd 24(%r12), %xmm0
    movsd %xmm0, 240(%rsp)
    
    # FR[4] = (UR[4] + pR) * uR
    movsd 168(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    
    # Check hybrid
    cmp $1, %r8
    jne .no_hybrid
    
    mov (%rcx, %r10, 8), %r14
    cmp $1, %r14
    je .is_hybrid_shock
    mov 8(%rcx, %r10, 8), %r14
    cmp $1, %r14
    jne .no_hybrid
    
.is_hybrid_shock:
    movsd 64(%rsp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .hybrid_SL_pos
    
    movsd 72(%rsp), %xmm0  # SR
    comisd %xmm1, %xmm0
    jb .hybrid_SR_neg
    
    # Hybrid HLLC
    movsd 72(%rsp), %xmm0  # SR
    movsd 64(%rsp), %xmm1  # SL
    subsd %xmm1, %xmm0     # SR - SL
    movsd %xmm0, 256(%rsp)
    
    movsd 72(%rsp), %xmm0  # SR
    movsd 64(%rsp), %xmm1  # SL
    mulsd %xmm1, %xmm0     # SR * SL
    
    xor %r14, %r14
.hybrid_loop:
    cmp $5, %r14
    jge .next_face
    
    movsd 72(%rsp), %xmm1  # SR
    mulsd 176(%rsp, %r14, 8), %xmm1  # SR * FL[v]
    
    movsd 64(%rsp), %xmm2  # SL
    mulsd 216(%rsp, %r14, 8), %xmm2  # SL * FR[v]
    subsd %xmm2, %xmm1     # SR*FL[v] - SL*FR[v]
    
    movsd 136(%rsp, %r14, 8), %xmm2  # UR[v]
    movsd 96(%rsp, %r14, 8), %xmm3   # UL[v]
    subsd %xmm3, %xmm2     # UR[v] - UL[v]
    mulsd %xmm0, %xmm2     # SR*SL*(UR[v]-UL[v])
    
    addsd %xmm2, %xmm1
    divsd 256(%rsp), %xmm1
    
    movsd %xmm1, (%r13, %r14, 8)
    inc %r14
    jmp .hybrid_loop
    
.hybrid_SL_pos:
    xor %r14, %r14
.hybrid_FL_loop:
    cmp $5, %r14
    jge .next_face
    movsd 176(%rsp, %r14, 8), %xmm0
    movsd %xmm0, (%r13, %r14, 8)
    inc %r14
    jmp .hybrid_FL_loop
    
.hybrid_SR_neg:
    xor %r14, %r14
.hybrid_FR_loop:
    cmp $5, %r14
    jge .next_face
    movsd 216(%rsp, %r14, 8), %xmm0
    movsd %xmm0, (%r13, %r14, 8)
    inc %r14
    jmp .hybrid_FR_loop
    
.no_hybrid:
    movsd 64(%rsp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .SL_nonneg
    
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    movsd 24(%rsp), %xmm0  # rR
    mulsd 32(%rsp), %xmm0  # *uR
    movsd 72(%rsp), %xmm2  # SR
    movsd 32(%rsp), %xmm3  # uR
    subsd %xmm3, %xmm2     # SR-uR
    mulsd %xmm2, %xmm0     # rR*uR*(SR-uR)
    
    movsd 0(%rsp), %xmm2   # rL
    mulsd 8(%rsp), %xmm2   # *uL
    movsd 64(%rsp), %xmm3  # SL
    movsd 8(%rsp), %xmm4   # uL
    subsd %xmm4, %xmm3     # SL-uL
    mulsd %xmm3, %xmm2     # rL*uL*(SL-uL)
    subsd %xmm2, %xmm0
    
    addsd 16(%rsp), %xmm0  # +pL
    subsd 40(%rsp), %xmm0  # -pR
    
    # denominator
    movsd 24(%rsp), %xmm2  # rR
    movsd 72(%rsp), %xmm3  # SR
    movsd 32(%rsp), %xmm4  # uR
    subsd %xmm4, %xmm3     # SR-uR
    mulsd %xmm3, %xmm2
    
    movsd 0(%rsp), %xmm3   # rL
    movsd 64(%rsp), %xmm4  # SL
    movsd 8(%rsp), %xmm5   # uL
    subsd %xmm5, %xmm4     # SL-uL
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    divsd %xmm2, %xmm0
    movsd %xmm0, 256(%rsp)  # qs
    
    # nL = SL - uL, dL = SL - qs
    movsd 64(%rsp), %xmm0  # SL
    movsd 8(%rsp), %xmm1   # uL
    subsd %xmm1, %xmm0
    movsd %xmm0, 264(%rsp)  # nL
    
    movsd 64(%rsp), %xmm0  # SL
    movsd 256(%rsp), %xmm1 # qs
    subsd %xmm1, %xmm0
    movsd %xmm0, 272(%rsp)  # dL
    
    # nR = SR - uR, dR = SR - qs
    movsd 72(%rsp), %xmm0  # SR
    movsd 32(%rsp), %xmm1  # uR
    subsd %xmm1, %xmm0
    movsd %xmm0, 280(%rsp)  # nR
    
    movsd 72(%rsp), %xmm0  # SR
    movsd 256(%rsp), %xmm1 # qs
    subsd %xmm1, %xmm0
    movsd %xmm0, 288(%rsp)  # dR
    
    # ps = rL * nL * (qs - uL) + pL
    movsd 0(%rsp), %xmm0   # rL
    mulsd 264(%rsp), %xmm0 # *nL
    movsd 256(%rsp), %xmm1 # qs
    movsd 8(%rsp), %xmm2   # uL
    subsd %xmm2, %xmm1     # qs-uL
    mulsd %xmm1, %xmm0
    addsd 16(%rsp), %xmm0  # +pL
    movsd %xmm0, 296(%rsp)  # ps
    
    movsd 256(%rsp), %xmm0  # qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .qs_nonneg
    
    # qs < 0
    movsd 72(%rsp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .SR_neg
    
    # 0 <= SR, use right
    movsd 72(%rsp), %xmm0  # S = SR
    lea 216(%rsp), %r14     # FF = FR
    lea 136(%rsp), %r15     # U = UR
    
    # US[0] = UR[0] * nR / dR
    movsd 136(%rsp), %xmm1 # UR[0]
    mulsd 280(%rsp), %xmm1 # *nR
    divsd 288(%rsp), %xmm1 # /dR
    movsd %xmm1, 304(%rsp)
    
    # US[1] = US[0] * qs
    movsd 304(%rsp), %xmm1
    mulsd 256(%rsp), %xmm1 # *qs
    movsd %xmm1, 312(%rsp)
    
    # US[2] = UR[2] * nR / dR
    movsd 152(%rsp), %xmm1 # UR[2]
    mulsd 280(%rsp), %xmm1 # *nR
    divsd 288(%rsp), %xmm1 # /dR
    movsd %xmm1, 320(%rsp)
    
    # US[3] = UR[3] * nR / dR
    movsd 160(%rsp), %xmm1 # UR[3]
    mulsd 280(%rsp), %xmm1 # *nR
    divsd 288(%rsp), %xmm1 # /dR
    movsd %xmm1, 328(%rsp)
    
    # US[4] = UR[4] * nR / dR + (ps*qs - pR*uR) / dR
    movsd 168(%rsp), %xmm1 # UR[4]
    mulsd 280(%rsp), %xmm1 # *nR
    divsd 288(%rsp), %xmm1 # /dR
    
    movsd 296(%rsp), %xmm2 # ps
    mulsd 256(%rsp), %xmm2 # *qs
    movsd 40(%rsp), %xmm3  # pR
    mulsd 32(%rsp), %xmm3  # *uR
    subsd %xmm3, %xmm2     # ps*qs - pR*uR
    divsd 288(%rsp), %xmm2 # /dR
    addsd %xmm2, %xmm1
    movsd %xmm1, 336(%rsp)
    
    jmp .apply_hllc
    
.qs_nonneg:
    # qs >= 0, use left
    movsd 64(%rsp), %xmm0  # S = SL
    lea 176(%rsp), %r14     # FF = FL
    lea 96(%rsp), %r15      # U = UL
    
    # US[0] = UL[0] * nL / dL
    movsd 96(%rsp), %xmm1  # UL[0]
    mulsd 264(%rsp), %xmm1 # *nL
    divsd 272(%rsp), %xmm1 # /dL
    movsd %xmm1, 304(%rsp)
    
    # US[1] = US[0] * qs
    movsd 304(%rsp), %xmm1
    mulsd 256(%rsp), %xmm1 # *qs
    movsd %xmm1, 312(%rsp)
    
    # US[2] = UL[2] * nL / dL
    movsd 112(%rsp), %xmm1 # UL[2]
    mulsd 264(%rsp), %xmm1 # *nL
    divsd 272(%rsp), %xmm1 # /dL
    movsd %xmm1, 320(%rsp)
    
    # US[3] = UL[3] * nL / dL
    movsd 120(%rsp), %xmm1 # UL[3]
    mulsd 264(%rsp), %xmm1 # *nL
    divsd 272(%rsp), %xmm1 # /dL
    movsd %xmm1, 328(%rsp)
    
    # US[4] = UL[4] * nL / dL + (ps*qs - pL*uL) / dL
    movsd 128(%rsp), %xmm1 # UL[4]
    mulsd 264(%rsp), %xmm1 # *nL
    divsd 272(%rsp), %xmm1 # /dL
    
    movsd 296(%rsp), %xmm2 # ps
    mulsd 256(%rsp), %xmm2 # *qs
    movsd 16(%rsp), %xmm3  # pL
    mulsd 8(%rsp), %xmm3   # *uL
    subsd %xmm3, %xmm2     # ps*qs - pL*uL
    divsd 272(%rsp), %xmm2 # /dL
    addsd %xmm2, %xmm1
    movsd %xmm1, 336(%rsp)
    
    jmp .apply_hllc
    
.SR_neg:
    # SR < 0, use FR
    xor %r14b, %r14b
.use_FR_loop:
    cmp $5, %r14
    jge .next_face
    movsd 216(%rsp, %r14, 8), %xmm0
    movsd %xmm0, (%r13, %r14, 8)
    inc %r14
    jmp .use_FR_loop
    
.apply_hllc:
    # F[v] = FF[v] + S * (US[v] - U[v])
    xor %r14, %r14
.hllc_loop:
    cmp $5, %r14
    jge .next_face
    
    movsd 304(%rsp, %r14, 8), %xmm1  # US[v]
    movsd (%r15, %r14, 8), %xmm2     # U[v]
    subsd %xmm2, %xmm1               # US[v] - U[v]
    mulsd %xmm0, %xmm1               # S * (US[v] - U[v])
    
    movsd (%r14), %xmm2              # FF[v]
    addsd %xmm1, %xmm2
    
    movsd %xmm2, (%r13, %r14, 8)
    inc %r14
    jmp .hllc_loop
    
.SL_nonneg:
    # SL >= 0, use FL
    xor %r14, %r14
.use_FL_loop:
    cmp $5, %r14
    jge .next_face
    movsd 176(%rsp, %r14, 8), %xmm0
    movsd %xmm0, (%r13, %r14, 8)
    inc %r14
    jmp .use_FL_loop
    
.zero_flux:
    xorpd %xmm0, %xmm0
    xor %r14, %r14
.zero_loop:
    cmp $5, %r14
    jge .next_face
    movsd %xmm0, (%r13, %r14, 8)
    inc %r14
    jmp .zero_loop
    
.next_face:
    inc %r10
    jmp .loop_faces
    
.end_loop:
    add $384, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC0:
    .double 0.5
