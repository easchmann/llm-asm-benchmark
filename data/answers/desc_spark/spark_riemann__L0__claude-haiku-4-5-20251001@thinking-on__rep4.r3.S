.section .text
.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $512, %rsp
    
    # Parameters:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid
    # xmm0 = tiny, r9 = flux
    
    movsd %xmm0, 0(%rsp)    # save tiny
    
    xorq %r10, %r10         # face counter
    
.L_face_loop:
    cmpq %rdi, %r10
    jg .L_face_loop_end
    
    # Calculate addresses
    movq %r10, %rax
    imulq $56, %rax         # 7 * 8 per cell
    leaq 0(%rdx, %rax), %r12    # L = qp + 7*f
    
    movq %r10, %r11
    incq %r11
    imulq $56, %r11
    leaq 0(%rsi, %r11), %r13    # R = qm + 7*(f+1)
    
    movq %r10, %rax
    imulq $40, %rax         # 5 * 8 per flux face
    leaq 0(%r9, %rax), %r14     # F = flux + 5*f
    
    # Load left state
    movsd 0(%r12), %xmm1    # rL
    movsd 8(%r12), %xmm2    # uL
    movsd 16(%r12), %xmm3   # vL
    movsd 24(%r12), %xmm4   # wL
    movsd 32(%r12), %xmm5   # pL
    movsd 40(%r12), %xmm6   # gamL
    movsd 48(%r12), %xmm7   # rhoeL
    
    movsd %xmm3, 184(%rsp)
    movsd %xmm4, 192(%rsp)
    
    # Load right state
    movsd 0(%r13), %xmm8    # rR
    movsd 8(%r13), %xmm9    # uR
    movsd 16(%r13), %xmm10  # vR
    movsd 24(%r13), %xmm11  # wR
    movsd 32(%r13), %xmm12  # pR
    movsd 40(%r13), %xmm13  # gamR
    movsd 48(%r13), %xmm14  # rhoeR
    
    movsd %xmm10, 200(%rsp)
    movsd %xmm11, 208(%rsp)
    
    # Check for tiny values
    movsd 0(%rsp), %xmm0    # tiny
    xorpd %xmm15, %xmm15
    
    # if ((rL < tiny && rL > 0) || ...)
    ucomisd %xmm15, %xmm1
    jp .L_check_rR
    jbe .L_check_rR
    ucomisd %xmm1, %xmm0
    jbe .L_check_rR
    jmp .L_zero_flux
    
.L_check_rR:
    ucomisd %xmm15, %xmm8
    jp .L_check_pL
    jbe .L_check_pL
    ucomisd %xmm8, %xmm0
    jbe .L_check_pL
    jmp .L_zero_flux
    
.L_check_pL:
    ucomisd %xmm15, %xmm5
    jp .L_check_pR
    jbe .L_check_pR
    ucomisd %xmm5, %xmm0
    jbe .L_check_pR
    jmp .L_zero_flux
    
.L_check_pR:
    ucomisd %xmm15, %xmm12
    jp .L_compute_speeds
    jbe .L_compute_speeds
    ucomisd %xmm12, %xmm0
    jbe .L_compute_speeds
    jmp .L_zero_flux
    
.L_zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r14)
    movsd %xmm0, 8(%r14)
    movsd %xmm0, 16(%r14)
    movsd %xmm0, 24(%r14)
    movsd %xmm0, 32(%r14)
    jmp .L_next_face
    
.L_compute_speeds:
    # cL = sqrt(gamL * pL / rL)
    movsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm3
    
    # cR = sqrt(gamR * pR / rR)
    movsd %xmm12, %xmm0
    mulsd %xmm13, %xmm0
    divsd %xmm8, %xmm0
    sqrtsd %xmm0, %xmm4
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm2, %xmm0
    subsd %xmm3, %xmm0      # uL - cL
    movsd %xmm9, %xmm11
    subsd %xmm4, %xmm11     # uR - cR
    
    comisd %xmm11, %xmm0    # compare
    jbe .L_sl_use_left
    movsd %xmm11, %xmm0     # use right
.L_sl_use_left:
    movsd %xmm0, 168(%rsp)
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm2, %xmm0
    addsd %xmm3, %xmm0      # uL + cL
    movsd %xmm9, %xmm11
    addsd %xmm4, %xmm11     # uR + cR
    
    comisd %xmm11, %xmm0    # compare
    jae .L_sr_use_left
    movsd %xmm11, %xmm0     # use right
.L_sr_use_left:
    movsd %xmm0, 176(%rsp)
    
    # Compute u2L, u2R
    movsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    movsd 184(%rsp), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm0
    movsd 192(%rsp), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm0, 216(%rsp)
    
    movsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    movsd 200(%rsp), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm0
    movsd 208(%rsp), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm0, 224(%rsp)
    
    # Compute UL
    movsd %xmm1, 8(%rsp)
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rsp)
    movsd %xmm1, %xmm0
    mulsd 184(%rsp), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd %xmm1, %xmm0
    mulsd 192(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)
    
    movq $0x3fe0000000000000, %rax
    movq %rax, 232(%rsp)
    movsd 232(%rsp), %xmm0
    
    movsd 216(%rsp), %xmm11
    mulsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11
    addsd %xmm7, %xmm11
    movsd %xmm11, 40(%rsp)
    
    # Compute UR
    movsd %xmm8, 48(%rsp)
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 56(%rsp)
    movsd %xmm8, %xmm0
    mulsd 200(%rsp), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd %xmm8, %xmm0
    mulsd 208(%rsp), %xmm0
    movsd %xmm0, 72(%rsp)
    
    movsd 224(%rsp), %xmm11
    mulsd %xmm8, %xmm11
    movsd 232(%rsp), %xmm0
    mulsd %xmm0, %xmm11
    addsd %xmm14, %xmm11
    movsd %xmm11, 80(%rsp)
    
    # Compute FL
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm5, %xmm11
    movsd %xmm11, 96(%rsp)
    movsd %xmm0, %xmm11
    mulsd 184(%rsp), %xmm11
    movsd %xmm11, 104(%rsp)
    movsd %xmm0, %xmm11
    mulsd 192(%rsp), %xmm11
    movsd %xmm11, 112(%rsp)
    movsd 40(%rsp), %xmm11
    addsd %xmm5, %xmm11
    movsd %xmm11, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 120(%rsp)
    
    # Compute FR
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)
    movsd %xmm0, %xmm11
    mulsd %xmm9, %xmm11
    addsd %xmm12, %xmm11
    movsd %xmm11, 136(%rsp)
    movsd %xmm0, %xmm11
    mulsd 200(%rsp), %xmm11
    movsd %xmm11, 144(%rsp)
    movsd %xmm0, %xmm11
    mulsd 208(%rsp), %xmm11
    movsd %xmm11, 152(%rsp)
    movsd 80(%rsp), %xmm11
    addsd %xmm12, %xmm11
    movsd %xmm11, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 160(%rsp)
    
    # Check hybrid
    cmpq $0, %r8
    je .L_not_hybrid
    
    cmpq $0, %rcx
    je .L_not_hybrid
    
    movq (%rcx, %r10, 8), %rax
    cmpq $0, %rax
    jne .L_hybrid_shock
    
    movq 8(%rcx, %r10, 8), %rbx
    cmpq $0, %rbx
    je .L_not_hybrid
    
.L_hybrid_shock:
    movsd 168(%rsp), %xmm0
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    ja .L_sl_pos_hybrid
    
    # Check SR
    movsd 176(%rsp), %xmm0
    comisd %xmm15, %xmm0
    jb .L_sr_neg_hybrid
    
    # Hybrid HLLC
    movsd 176(%rsp), %xmm0
    movsd 168(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 240(%rsp)
    
    xorq %rbx, %rbx
.L_hybrid_hllc_loop:
    cmpq $5, %rbx
    je .L_next_face
    
    movq %rbx, %rax
    imulq $8, %rax
    
    movsd 88(%rsp, %rax), %xmm0
    movsd 176(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd 128(%rsp, %rax), %xmm0
    movsd 168(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd 48(%rsp, %rax), %xmm2
    movsd 8(%rsp, %rax), %xmm3
    subsd %xmm3, %xmm2
    
    movsd 176(%rsp), %xmm3
    movsd 168(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm2, %xmm4
    
    addsd %xmm4, %xmm1
    movsd 240(%rsp), %xmm4
    divsd %xmm4, %xmm1
    
    movsd %xmm1, (%r14, %rax)
    
    incq %rbx
    jmp .L_hybrid_hllc_loop
    
.L_sl_pos_hybrid:
    xorq %rbx, %rbx
.L_fl_hybrid_loop:
    cmpq $5, %rbx
    je .L_next_face
    movq %rbx, %rax
    imulq $8, %rax
    movsd 88(%rsp, %rax), %xmm0
    movsd %xmm0, (%r14, %rax)
    incq %rbx
    jmp .L_fl_hybrid_loop
    
.L_sr_neg_hybrid:
    xorq %rbx, %rbx
.L_fr_hybrid_loop:
    cmpq $5, %rbx
    je .L_next_face
    movq %rbx, %rax
    imulq $8, %rax
    movsd 128(%rsp, %rax), %xmm0
    movsd %xmm0, (%r14, %rax)
    incq %rbx
    jmp .L_fr_hybrid_loop
    
.L_not_hybrid:
    movsd 168(%rsp), %xmm0
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    ja .L_sl_positive
    
    # Compute HLLC
    # qs = (rR * uR * (SR - uR) - rL * uL * (SL - uL) + pL - pR)
    #    / (rR * (SR - uR) - rL * (SL - uL))
    
    movsd 176(%rsp), %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm0, 240(%rsp)  # SR - uR
    
    movsd 168(%rsp), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm0, 248(%rsp)  # SL - uL
    
    # Numerator
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd 240(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd 248(%rsp), %xmm1
    mulsd %xmm1, %xmm3
    
    subsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    subsd %xmm12, %xmm0
    movsd %xmm0, 256(%rsp)
    
    # Denominator
    movsd %xmm8, %xmm0
    movsd 240(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm1, %xmm3
    movsd 248(%rsp), %xmm1
    mulsd %xmm1, %xmm3
    
    subsd %xmm3, %xmm0
    movsd %xmm0, 264(%rsp)
    
    movsd 256(%rsp), %xmm0
    movsd 264(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 272(%rsp)  # qs
    
    comisd %xmm15, %xmm0
    jb .L_qs_negative
    
    # qs >= 0, left side
    movsd 168(%rsp), %xmm1
    subsd %xmm2, %xmm1
    movsd %xmm1, 280(%rsp)  # nL = SL - uL
    
    movsd 168(%rsp), %xmm1
    movsd 272(%rsp), %xmm0
    subsd %xmm0, %xmm1
    movsd %xmm1, 288(%rsp)  # dL = SL - qs
    
    # ps = rL * nL * (qs - uL) + pL
    movsd %xmm1, %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 272(%rsp), %xmm1
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, 296(%rsp)
    
    # US[0] = UL[0] * nL / dL
    movsd 8(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 288(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 304(%rsp)
    
    # US[1] = US[0] * qs
    movsd %xmm0, %xmm1
    movsd 272(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 312(%rsp)
    
    # US[2]
    movsd 24(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 288(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 320(%rsp)
    
    # US[3]
    movsd 32(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 288(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 328(%rsp)
    
    # US[4]
    movsd 40(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 288(%rsp), %xmm1
    divsd %xmm1, %xmm0
    
    movsd 296(%rsp), %xmm1
    movsd 272(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    movsd 288(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    addsd %xmm1, %xmm0
    movsd %xmm0, 336(%rsp)
    
    movsd 168(%rsp), %xmm15
    
    xorq %rbx, %rbx
.L_qs_pos_loop:
    cmpq $5, %rbx
    je .L_next_face
    movq %rbx, %rax
    imulq $8, %rax
    movsd 304(%rsp, %rax), %xmm0
    movsd 8(%rsp, %rax), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd 88(%rsp, %rax), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %rax)
    incq %rbx
    jmp .L_qs_pos_loop
    
.L_qs_negative:
    movsd 176(%rsp), %xmm0
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    jb .L_sr_negative
    
    # qs < 0, SR >= 0, right side
    movsd 176(%rsp), %xmm1
    subsd %xmm9, %xmm1
    movsd %xmm1, 280(%rsp)  # nR
    
    movsd 176(%rsp), %xmm1
    movsd 272(%rsp), %xmm0
    subsd %xmm0, %xmm1
    movsd %xmm1, 288(%rsp)  # dR
    
    # ps
    movsd %xmm8, %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 272(%rsp), %xmm1
    subsd %xmm9, %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 296(%rsp)
    
    # US[0]
    movsd 48(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 288(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 304(%rsp)
    
    # US[1]
    movsd %xmm0, %xmm1
    movsd 272(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 312(%rsp)
    
    # US[2]
    movsd 64(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 288(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 320(%rsp)
    
    # US[3]
    movsd 72(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 288(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 328(%rsp)
    
    # US[4]
    movsd 80(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 288(%rsp), %xmm1
    divsd %xmm1, %xmm0
    
    movsd 296(%rsp), %xmm1
    movsd 272(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm12, %xmm2
    mulsd %xmm9, %xmm2
    subsd %xmm2, %xmm1
    movsd 288(%rsp), %xmm2
    divsd %xmm2, %xmm1
    
    addsd %xmm1, %xmm0
    movsd %xmm0, 336(%rsp)
    
    movsd 176(%rsp), %xmm15
    
    xorq %rbx, %rbx
.L_qs_right_loop:
    cmpq $5, %rbx
    je .L_next_face
    movq %rbx, %rax
    imulq $8, %rax
    movsd 304(%rsp, %rax), %xmm0
    movsd 48(%rsp, %rax), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd 128(%rsp, %rax), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %rax)
    incq %rbx
    jmp .L_qs_right_loop
    
.L_sr_negative:
    xorq %rbx, %rbx
.L_sr_neg_loop:
    cmpq $5, %rbx
    je .L_next_face
    movq %rbx, %rax
    imulq $8, %rax
    movsd 128(%rsp, %rax), %xmm0
    movsd %xmm0, (%r14, %rax)
    incq %rbx
    jmp .L_sr_neg_loop
    
.L_sl_positive:
    xorq %rbx, %rbx
.L_fl_loop:
    cmpq $5, %rbx
    je .L_next_face
    movq %rbx, %rax
    imulq $8, %rax
    movsd 88(%rsp, %rax), %xmm0
    movsd %xmm0, (%r14, %rax)
    incq %rbx
    jmp .L_fl_loop
    
.L_next_face:
    incq %r10
    jmp .L_face_loop
    
.L_face_loop_end:
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
