.section .rodata
.align 8
half_val: .double 0.5

.text
.globl spark_riemann

spark_riemann:
    pushq %rbx
    subq $360, %rsp
    
    // Save tiny at offset 0
    movsd %xmm0, 0(%rsp)
    xorl %r10d, %r10d
    
.loop_faces:
    cmpq %rdi, %r10
    jg .done
    
    // Compute offsets: L = qp + 7*f, R = qm + 7*(f+1)
    movq %r10, %rax
    imulq $56, %rax
    lea 56(%rax), %r11
    
    // Load L state (qp + f*56)
    movsd (%rdx, %rax), %xmm0
    movsd 8(%rdx, %rax), %xmm1
    movsd 16(%rdx, %rax), %xmm2
    movsd 24(%rdx, %rax), %xmm3
    movsd 32(%rdx, %rax), %xmm4
    movsd 40(%rdx, %rax), %xmm5
    movsd 48(%rdx, %rax), %xmm6
    
    // Load R state (qm + (f+1)*56)
    movsd (%rsi, %r11), %xmm7
    movsd 8(%rsi, %r11), %xmm8
    movsd 16(%rsi, %r11), %xmm9
    movsd 24(%rsi, %r11), %xmm10
    movsd 32(%rsi, %r11), %xmm11
    movsd 40(%rsi, %r11), %xmm12
    movsd 48(%rsi, %r11), %xmm13
    
    // Store L and R on stack for later use
    movsd %xmm0, 8(%rsp)
    movsd %xmm1, 16(%rsp)
    movsd %xmm2, 24(%rsp)
    movsd %xmm3, 32(%rsp)
    movsd %xmm4, 40(%rsp)
    movsd %xmm5, 48(%rsp)
    movsd %xmm6, 56(%rsp)
    movsd %xmm7, 64(%rsp)
    movsd %xmm8, 72(%rsp)
    movsd %xmm9, 80(%rsp)
    movsd %xmm10, 88(%rsp)
    movsd %xmm11, 96(%rsp)
    movsd %xmm12, 104(%rsp)
    movsd %xmm13, 112(%rsp)
    
    // Tiny check: if any of (0 < rL < tiny), (0 < rR < tiny), (0 < pL < tiny), (0 < pR < tiny)
    xorpd %xmm14, %xmm14
    movsd 0(%rsp), %xmm15
    
    // Check rL in (0, tiny)
    comisd %xmm14, %xmm0
    jle .check_rR_tiny
    comisd %xmm15, %xmm0
    jb .zero_flux
.check_rR_tiny:
    comisd %xmm14, %xmm7
    jle .check_pL_tiny
    comisd %xmm15, %xmm7
    jb .zero_flux
.check_pL_tiny:
    comisd %xmm14, %xmm4
    jle .check_pR_tiny
    comisd %xmm15, %xmm4
    jb .zero_flux
.check_pR_tiny:
    comisd %xmm14, %xmm11
    jle .compute_sounds
    comisd %xmm15, %xmm11
    jae .compute_sounds
    
.zero_flux:
    movq %r10, %rax
    imulq $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9, %rax)
    movsd %xmm0, 8(%r9, %rax)
    movsd %xmm0, 16(%r9, %rax)
    movsd %xmm0, 24(%r9, %rax)
    movsd %xmm0, 32(%r9, %rax)
    incq %r10
    jmp .loop_faces
    
.compute_sounds:
    // cL = sqrt(gamma_L * p_L / rho_L)
    movsd 48(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    movsd 8(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)
    
    // cR = sqrt(gamma_R * p_R / rho_R)
    movsd 104(%rsp), %xmm0
    movsd 96(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 128(%rsp)
    
    // SL = min(uL - cL, uR - cR)
    movsd 16(%rsp), %xmm0
    movsd 120(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1
    movsd 128(%rsp), %xmm2
    subsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jle .sl_min
    movsd %xmm1, %xmm0
.sl_min:
    movsd %xmm0, 136(%rsp)
    
    // SR = max(uL + cL, uR + cR)
    movsd 16(%rsp), %xmm0
    movsd 120(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1
    movsd 128(%rsp), %xmm2
    addsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jge .sr_max
    movsd %xmm1, %xmm0
.sr_max:
    movsd %xmm0, 144(%rsp)
    
    // u2L = uL^2 + vL^2 + wL^2
    movsd 16(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 24(%rsp), %xmm1
    movsd %xmm1, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    movsd %xmm1, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 152(%rsp)
    
    // u2R = uR^2 + vR^2 + wR^2
    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 80(%rsp), %xmm1
    movsd %xmm1, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    movsd %xmm1, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 160(%rsp)
    
    // UL[0] = rL
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    
    // UL[1] = rL * uL
    movsd 16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 176(%rsp)
    
    // UL[2] = rL * vL
    movsd 24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 184(%rsp)
    
    // UL[3] = rL * wL
    movsd 32(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 192(%rsp)
    
    // UL[4] = 0.5*rL*u2L + rhoeL
    movsd 152(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd half_val(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd 56(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 200(%rsp)
    
    // UR[0] = rR
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    // UR[1] = rR * uR
    movsd 72(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 216(%rsp)
    
    // UR[2] = rR * vR
    movsd 80(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 224(%rsp)
    
    // UR[3] = rR * wR
    movsd 88(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 232(%rsp)
    
    // UR[4] = 0.5*rR*u2R + rhoeR
    movsd 160(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd half_val(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd 112(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 240(%rsp)
    
    // FL[0] = rL * uL
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 248(%rsp)
    
    // FL[1] = FL[0]*uL + pL
    movsd 16(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd 40(%rsp), %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, 256(%rsp)
    
    // FL[2] = FL[0]*vL
    movsd 24(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 264(%rsp)
    
    // FL[3] = FL[0]*wL
    movsd 32(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 272(%rsp)
    
    // FL[4] = (UL[4]+pL)*uL
    movsd 200(%rsp), %xmm1
    movsd 40(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 280(%rsp)
    
    // FR[0] = rR * uR
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 288(%rsp)
    
    // FR[1] = FR[0]*uR + pR
    movsd 72(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd 96(%rsp), %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, 296(%rsp)
    
    // FR[2] = FR[0]*vR
    movsd 80(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 304(%rsp)
    
    // FR[3] = FR[0]*wR
    movsd 88(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 312(%rsp)
    
    // FR[4] = (UR[4]+pR)*uR
    movsd 240(%rsp), %xmm1
    movsd 96(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 320(%rsp)
    
    // Check hybrid mode
    testq %r8, %r8
    jz .standard_riemann
    
    movq (%rcx, %r10, 8), %rax
    orq 8(%rcx, %r10, 8), %rax
    testq %rax, %rax
    jz .standard_riemann
    
    // Hybrid mode
    movsd 136(%rsp), %xmm0
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm0
    jg .hybrid_fl
    
    movsd 144(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jl .hybrid_fr
    
    // Hybrid intermediate
    movq %r10, %rax
    imulq $40, %rax
    movsd 144(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    
    xorl %ebx, %ebx
.hybrid_int_loop:
    cmpq $5, %rbx
    jge .next_face
    
    movsd 248(%rsp, %rbx, 8), %xmm1
    movsd 288(%rsp, %rbx, 8), %xmm2
    movsd 168(%rsp, %rbx, 8), %xmm3
    movsd 208(%rsp, %rbx, 8), %xmm4
    
    movsd 144(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    movsd 136(%rsp), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    
    movsd 144(%rsp), %xmm6
    movsd 136(%rsp), %xmm7
    mulsd %xmm7, %xmm6
    
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    
    divsd %xmm0, %xmm5
    movsd %xmm5, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .hybrid_int_loop
    
.hybrid_fl:
    movq %r10, %rax
    imulq $40, %rax
    xorl %ebx, %ebx
.hybrid_fl_copy:
    cmpq $5, %rbx
    jge .next_face
    movsd 248(%rsp, %rbx, 8), %xmm0
    movsd %xmm0, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .hybrid_fl_copy
    
.hybrid_fr:
    movq %r10, %rax
    imulq $40, %rax
    xorl %ebx, %ebx
.hybrid_fr_copy:
    cmpq $5, %rbx
    jge .next_face
    movsd 288(%rsp, %rbx, 8), %xmm0
    movsd %xmm0, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .hybrid_fr_copy
    
.standard_riemann:
    movsd 136(%rsp), %xmm0
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm0
    jge .std_use_fl
    
    // qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    subsd %xmm1, %xmm2
    
    movsd 8(%rsp), %xmm3
    movsd 16(%rsp), %xmm4
    movsd 136(%rsp), %xmm5
    subsd %xmm4, %xmm5
    
    movsd %xmm2, 328(%rsp)
    movsd %xmm5, 336(%rsp)
    
    movsd %xmm0, %xmm2
    movsd 328(%rsp), %xmm6
    mulsd %xmm6, %xmm2
    
    movsd %xmm3, %xmm6
    movsd 336(%rsp), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd 40(%rsp), %xmm7
    movsd 96(%rsp), %xmm8
    subsd %xmm8, %xmm7
    
    movsd %xmm2, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm6, %xmm9
    mulsd %xmm4, %xmm9
    
    subsd %xmm6, %xmm2
    
    addsd %xmm7, %xmm2
    
    addsd %xmm9, %xmm8
    subsd %xmm6, %xmm8
    
    divsd %xmm8, %xmm2
    movsd %xmm2, 344(%rsp)
    
    // ps = rL*(SL-uL)*(qs-uL) + pL
    movsd 8(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 344(%rsp), %xmm0
    movsd 16(%rsp), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 40(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 352(%rsp)
    
    // Check qs >= 0
    movsd 344(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jge .std_left_fan
    
    // Check SR >= 0
    movsd 144(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jge .std_right_fan
    
    // Use FR
    movq %r10, %rax
    imulq $40, %rax
    xorl %ebx, %ebx
.std_use_fr:
    cmpq $5, %rbx
    jge .next_face
    movsd 288(%rsp, %rbx, 8), %xmm0
    movsd %xmm0, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .std_use_fr
    
.std_left_fan:
    // dL = SL - qs
    movsd 136(%rsp), %xmm0
    movsd 344(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 328(%rsp)
    
    movq %r10, %rax
    imulq $40, %rax
    xorl %ebx, %ebx
.std_left_loop:
    cmpq $5, %rbx
    jge .next_face
    
    // FF[v] + S*(US[v] - U[v]) where S = SL, U = UL, FF = FL
    // US[0] = UL[0] * (SL-uL) / (SL-qs)
    // US[1] = US[0] * qs
    // US[2] = UL[2] * (SL-uL) / (SL-qs)
    // US[3] = UL[3] * (SL-uL) / (SL-qs)
    // US[4] = UL[4] * (SL-uL) / (SL-qs) + (ps*qs - pL*uL) / (SL-qs)
    
    cmpq $0, %rbx
    jne .std_left_not_0
    
    // v=0: US[0] = UL[0] * nL / dL
    movsd 168(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 328(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd 248(%rsp), %xmm0
    movsd 136(%rsp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %rax)
    jmp .std_left_next
    
.std_left_not_0:
    cmpq $1, %rbx
    jne .std_left_not_1
    
    // v=1: US[1] = US[0] * qs (need to compute US[0])
    movsd 168(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 328(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd 344(%rsp), %xmm0
    mulsd %xmm1, %xmm0
    
    movsd 256(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    subsd %xmm0, %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, (%r9, %rax)
    jmp .std_left_next
    
.std_left_not_1:
    cmpq $2, %rbx
    jne .std_left_not_2
    
    // v=2: US[2] = UL[2] * nL / dL
    movsd 184(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 328(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd 264(%rsp), %xmm0
    movsd 136(%rsp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %rax)
    jmp .std_left_next
    
.std_left_not_2:
    cmpq $3, %rbx
    jne .std_left_not_3
    
    // v=3: US[3] = UL[3] * nL / dL
    movsd 192(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 328(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd 272(%rsp), %xmm0
    movsd 136(%rsp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %rax)
    jmp .std_left_next
    
.std_left_not_3:
    // v=4: US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL
    movsd 200(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 328(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd 352(%rsp), %xmm0
    movsd 344(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd 40(%rsp), %xmm0
    movsd 16(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    divsd 328(%rsp), %xmm2
    addsd %xmm2, %xmm1
    
    movsd 280(%rsp), %xmm0
    movsd 136(%rsp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %rax)
    
.std_left_next:
    addq $8, %rax
    incq %rbx
    jmp .std_left_loop
    
.std_right_fan:
    // dR = SR - qs
    movsd 144(%rsp), %xmm0
    movsd 344(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 328(%rsp)
    
    movq %r10, %rax
    imulq $40, %rax
    xorl %ebx, %ebx
.std_right_loop:
    cmpq $5, %rbx
    jge .next_face
    
    // nR = SR - uR
    movsd 144(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 336(%rsp)
    
    cmpq $0, %rbx
    jne .std_right_not_0
    
    // v=0: US[0] = UR[0] * nR / dR
    movsd 208(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 328(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd 288(%rsp), %xmm0
    movsd 144(%rsp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %rax)
    jmp .std_right_next
    
.std_right_not_0:
    cmpq $1, %rbx
    jne .std_right_not_1
    
    // v=1: US[1] = US[0] * qs
    movsd 208(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 328(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd 344(%rsp), %xmm0
    mulsd %xmm1, %xmm0
    
    movsd 296(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    subsd %xmm0, %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, (%r9, %rax)
    jmp .std_right_next
    
.std_right_not_1:
    cmpq $2, %rbx
    jne .std_right_not_2
    
    // v=2: US[2] = UR[2] * nR / dR
    movsd 224(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 328(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd 304(%rsp), %xmm0
    movsd 144(%rsp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %rax)
    jmp .std_right_next
    
.std_right_not_2:
    cmpq $3, %rbx
    jne .std_right_not_3
    
    // v=3: US[3] = UR[3] * nR / dR
    movsd 232(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 328(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd 312(%rsp), %xmm0
    movsd 144(%rsp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %rax)
    jmp .std_right_next
    
.std_right_not_3:
    // v=4: US[4] = UR[4]*nR/dR + (ps*qs - pR*uR)/dR
    movsd 240(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 328(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    movsd 352(%rsp), %xmm0
    movsd 344(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd 96(%rsp), %xmm0
    movsd 72(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    divsd 328(%rsp), %xmm2
    addsd %xmm2, %xmm1
    
    movsd 320(%rsp), %xmm0
    movsd 144(%rsp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %rax)
    
.std_right_next:
    addq $8, %rax
    incq %rbx
    jmp .std_right_loop
    
.std_use_fl:
    movq %r10, %rax
    imulq $40, %rax
    xorl %ebx, %ebx
.std_fl_copy:
    cmpq $5, %rbx
    jge .next_face
    movsd 248(%rsp, %rbx, 8), %xmm0
    movsd %xmm0, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .std_fl_copy
    
.next_face:
    incq %r10
    jmp .loop_faces
    
.done:
    addq $360, %rsp
    popq %rbx
    ret
