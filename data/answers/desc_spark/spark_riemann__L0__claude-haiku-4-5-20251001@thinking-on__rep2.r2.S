.globl spark_riemann
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $384, %rsp
    
    # Stack layout:
    # 0-47:   rL, uL, pL, rR, uR, pR
    # 48-95:  cL, cR, SL, SR, u2L, u2R
    # 96-239: UL, UR, FL, FR
    # 256-295: nL, dL, nR, dR, ps
    # 328: qs
    # 296-335: US (temporary storage, non-overlapping with U arrays)
    
    movsd %xmm0, 344(%rsp)  # tiny
    
    xor %r10, %r10  # f = 0
    
.loop_faces:
    cmp %rdi, %r10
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
    
    # Load state variables
    movsd (%r11), %xmm1     # rL
    movsd 8(%r11), %xmm2    # uL
    movsd 32(%r11), %xmm3   # pL
    movsd (%r12), %xmm4     # rR
    movsd 8(%r12), %xmm5    # uR
    movsd 32(%r12), %xmm6   # pR
    
    movsd %xmm1, 0(%rsp)
    movsd %xmm2, 8(%rsp)
    movsd %xmm3, 16(%rsp)
    movsd %xmm4, 24(%rsp)
    movsd %xmm5, 32(%rsp)
    movsd %xmm6, 40(%rsp)
    
    # Check tiny condition
    movsd 344(%rsp), %xmm7
    xorpd %xmm0, %xmm0
    xor %r14, %r14
    
    comisd %xmm7, %xmm1
    jae .check_rR_tiny
    comisd %xmm0, %xmm1
    jna .check_rR_tiny
    mov $1, %r14
.check_rR_tiny:
    test %r14, %r14
    jnz .zero_flux
    
    comisd %xmm7, %xmm4
    jae .check_pL_tiny
    comisd %xmm0, %xmm4
    jna .check_pL_tiny
    mov $1, %r14
.check_pL_tiny:
    test %r14, %r14
    jnz .zero_flux
    
    comisd %xmm7, %xmm3
    jae .check_pR_tiny
    comisd %xmm0, %xmm3
    jna .check_pR_tiny
    mov $1, %r14
.check_pR_tiny:
    test %r14, %r14
    jnz .zero_flux
    
    comisd %xmm7, %xmm6
    jae .calc_speeds
    comisd %xmm0, %xmm6
    jna .calc_speeds
    mov $1, %r14
.calc_speeds:
    test %r14, %r14
    jnz .zero_flux
    
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd 40(%r11), %xmm0
    mulsd 16(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 48(%rsp)
    
    # cR = sqrt(R[GAMC] * pR / rR)
    movsd 40(%r12), %xmm0
    mulsd 40(%rsp), %xmm0
    divsd 24(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 56(%rsp)
    
    # SL = min(uL - cL, uR - cR)
    movsd 8(%rsp), %xmm0
    subsd 48(%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    subsd 56(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jbe .sl_is_left
    movsd %xmm1, %xmm0
.sl_is_left:
    movsd %xmm0, 64(%rsp)
    
    # SR = max(uL + cL, uR + cR)
    movsd 8(%rsp), %xmm0
    addsd 48(%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    addsd 56(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .sr_is_left
    movsd %xmm1, %xmm0
.sr_is_left:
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
    
    # UL
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 104(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 16(%r11), %xmm0
    movsd %xmm0, 112(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 24(%r11), %xmm0
    movsd %xmm0, 120(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd .LC0(%rip), %xmm0
    addsd 48(%r11), %xmm0
    movsd %xmm0, 128(%rsp)
    
    # UR
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 136(%rsp)
    movsd 24(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
    movsd 24(%rsp), %xmm0
    mulsd 16(%r12), %xmm0
    movsd %xmm0, 152(%rsp)
    movsd 24(%rsp), %xmm0
    mulsd 24(%r12), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 24(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    mulsd .LC0(%rip), %xmm0
    addsd 48(%r12), %xmm0
    movsd %xmm0, 168(%rsp)
    
    # FL
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 176(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 16(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 176(%rsp), %xmm0
    mulsd 16(%r11), %xmm0
    movsd %xmm0, 192(%rsp)
    movsd 176(%rsp), %xmm0
    mulsd 24(%r11), %xmm0
    movsd %xmm0, 200(%rsp)
    movsd 128(%rsp), %xmm0
    addsd 16(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    # FR
    movsd 24(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd 216(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 216(%rsp), %xmm0
    mulsd 16(%r12), %xmm0
    movsd %xmm0, 232(%rsp)
    movsd 216(%rsp), %xmm0
    mulsd 24(%r12), %xmm0
    movsd %xmm0, 240(%rsp)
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
    movsd 64(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .hybrid_FL
    
    movsd 72(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .hybrid_FR
    
    movsd 72(%rsp), %xmm7
    subsd 64(%rsp), %xmm7
    
    movsd 72(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    
    xor %ecx, %ecx
.hybrid_hllc_loop:
    cmp $5, %ecx
    jge .next_face
    
    movsd 72(%rsp), %xmm2
    mulsd 176(%rsp, %rcx, 8), %xmm2
    movsd 64(%rsp), %xmm3
    mulsd 216(%rsp, %rcx, 8), %xmm3
    subsd %xmm3, %xmm2
    
    movsd 144(%rsp, %rcx, 8), %xmm3
    movsd 104(%rsp, %rcx, 8), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    
    divsd %xmm7, %xmm2
    movsd %xmm2, (%r13, %rcx, 8)
    inc %ecx
    jmp .hybrid_hllc_loop
    
.hybrid_FL:
    xor %ecx, %ecx
.hybrid_fl_loop:
    cmp $5, %ecx
    jge .next_face
    movsd 176(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .hybrid_fl_loop
    
.hybrid_FR:
    xor %ecx, %ecx
.hybrid_fr_loop:
    cmp $5, %ecx
    jge .next_face
    movsd 216(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .hybrid_fr_loop
    
.no_hybrid:
    movsd 64(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .use_FL
    
    # qs calculation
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
    movsd %xmm0, 328(%rsp)
    
    # nL = SL - uL
    movsd 64(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    
    # dL = SL - qs
    movsd 64(%rsp), %xmm0
    subsd 328(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    
    # nR = SR - uR
    movsd 72(%rsp), %xmm0
    subsd 32(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    
    # dR = SR - qs
    movsd 72(%rsp), %xmm0
    subsd 328(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    
    # ps = rL*nL*(qs-uL) + pL
    movsd 0(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    subsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 16(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    
    movsd 328(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .qs_pos
    
    # qs < 0
    movsd 72(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .use_FR
    
    # Use right state
    movsd 136(%rsp), %xmm0
    mulsd 272(%rsp), %xmm0
    divsd 280(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    
    movsd 296(%rsp), %xmm0
    mulsd 328(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    
    movsd 152(%rsp), %xmm0
    mulsd 272(%rsp), %xmm0
    divsd 280(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)
    
    movsd 160(%rsp), %xmm0
    mulsd 272(%rsp), %xmm0
    divsd 280(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    
    movsd 168(%rsp), %xmm0
    mulsd 272(%rsp), %xmm0
    divsd 280(%rsp), %xmm0
    
    movsd 288(%rsp), %xmm1
    mulsd 328(%rsp), %xmm1
    movsd 40(%rsp), %xmm2
    mulsd 32(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd 280(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 328(%rsp)
    
    movsd 72(%rsp), %xmm7
    
    xor %ecx, %ecx
.flux_right_loop:
    cmp $5, %ecx
    jge .next_face
    movsd 296(%rsp, %rcx, 8), %xmm0
    subsd 136(%rsp, %rcx, 8), %xmm0
    mulsd %xmm7, %xmm0
    addsd 216(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .flux_right_loop
    
.qs_pos:
    movsd 72(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .use_FL
    
    # Use left state
    movsd 96(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    
    movsd 296(%rsp), %xmm0
    mulsd 328(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    
    movsd 112(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)
    
    movsd 120(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    
    movsd 128(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    divsd 264(%rsp), %xmm0
    
    movsd 288(%rsp), %xmm1
    mulsd 328(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    mulsd 8(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd 264(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 328(%rsp)
    
    movsd 64(%rsp), %xmm7
    
    xor %ecx, %ecx
.flux_left_loop:
    cmp $5, %ecx
    jge .next_face
    movsd 296(%rsp, %rcx, 8), %xmm0
    subsd 96(%rsp, %rcx, 8), %xmm0
    mulsd %xmm7, %xmm0
    addsd 176(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .flux_left_loop
    
.use_FL:
    xor %ecx, %ecx
.use_fl_loop:
    cmp $5, %ecx
    jge .next_face
    movsd 176(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .use_fl_loop
    
.use_FR:
    xor %ecx, %ecx
.use_fr_loop:
    cmp $5, %ecx
    jge .next_face
    movsd 216(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .use_fr_loop
    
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
    add $384, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.LC0:
    .double 0.5
