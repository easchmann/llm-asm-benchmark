.globl spark_riemann

spark_riemann:
    # Arguments:
    # rdi = n (long)
    # rsi = qm (const double *)
    # rdx = qp (const double *)
    # rcx = shock (const long *)
    # r8 = hybrid (long)
    # xmm0 = tiny (double)
    # r9 = flux (double *)
    
    subq $400, %rsp
    
    # Stack layout:
    # [rsp+0-39]   = UL[5] (5 doubles)
    # [rsp+40-79]  = UR[5]
    # [rsp+80-119] = FL[5]
    # [rsp+120-159] = FR[5]
    # [rsp+160-199] = US[5]
    # [rsp+200-207] = tiny
    # [rsp+208-215] = cL
    # [rsp+216-223] = cR
    # [rsp+224-231] = SL
    # [rsp+232-239] = SR
    # [rsp+240-247] = qs
    # [rsp+248-255] = ps
    # [rsp+256-263] = nL
    # [rsp+264-271] = dL
    # [rsp+272-279] = nR
    # [rsp+280-287] = dR
    # [rsp+288-295] = S
    # [rsp+296-303] = temp
    
    movsd %xmm0, 200(%rsp)
    xorl %r10d, %r10d
    
.loop_faces:
    cmpq %rdi, %r10
    jg .done
    
    # Calculate addresses: L from qp[7*f], R from qm[7*(f+1)]
    movq %r10, %rax
    imulq $56, %rax          # f * 7 * 8
    movq %r10, %r11
    incq %r11
    imulq $56, %r11          # (f+1) * 7 * 8
    
    # Load left state L from qp
    movsd (%rdx, %rax), %xmm0       # L[DENS]
    movsd 8(%rdx, %rax), %xmm1      # L[VELX]
    movsd 16(%rdx, %rax), %xmm2     # L[VELY]
    movsd 24(%rdx, %rax), %xmm3     # L[VELZ]
    movsd 32(%rdx, %rax), %xmm4     # L[PRES]
    movsd 40(%rdx, %rax), %xmm5     # L[GAMC]
    movsd 48(%rdx, %rax), %xmm6     # L[RHOE]
    
    # Load right state R from qm
    movsd (%rsi, %r11), %xmm7       # R[DENS]
    movsd 8(%rsi, %r11), %xmm8      # R[VELX]
    movsd 16(%rsi, %r11), %xmm9     # R[VELY]
    movsd 24(%rsi, %r11), %xmm10    # R[VELZ]
    movsd 32(%rsi, %r11), %xmm11    # R[PRES]
    movsd 40(%rsi, %r11), %xmm12    # R[GAMC]
    movsd 48(%rsi, %r11), %xmm13    # R[RHOE]
    
    # Check tiny condition
    movsd 200(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    
    # (rL < tiny && rL > 0)
    comisd %xmm14, %xmm0
    jb .check_rL_pos
    jmp .check_rR
.check_rL_pos:
    comisd %xmm15, %xmm0
    ja .tiny_zero_flux
.check_rR:
    comisd %xmm14, %xmm7
    jb .check_rR_pos
    jmp .check_pL
.check_rR_pos:
    comisd %xmm15, %xmm7
    ja .tiny_zero_flux
.check_pL:
    comisd %xmm14, %xmm4
    jb .check_pL_pos
    jmp .check_pR
.check_pL_pos:
    comisd %xmm15, %xmm4
    ja .tiny_zero_flux
.check_pR:
    comisd %xmm14, %xmm11
    jb .check_pR_pos
    jmp .compute_main
.check_pR_pos:
    comisd %xmm15, %xmm11
    jna .compute_main
    
.tiny_zero_flux:
    movq %r10, %rax
    imulq $40, %rax
    xorpd %xmm15, %xmm15
    movsd %xmm15, (%r9, %rax)
    movsd %xmm15, 8(%r9, %rax)
    movsd %xmm15, 16(%r9, %rax)
    movsd %xmm15, 24(%r9, %rax)
    movsd %xmm15, 32(%r9, %rax)
    jmp .next_face
    
.compute_main:
    # Compute sound speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 208(%rsp)
    
    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 216(%rsp)
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm1, %xmm14
    subsd 208(%rsp), %xmm14
    movsd %xmm8, %xmm15
    subsd 216(%rsp), %xmm15
    comisd %xmm15, %xmm14
    jbe .sl_is_left
    movsd %xmm15, %xmm14
.sl_is_left:
    movsd %xmm14, 224(%rsp)
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm1, %xmm14
    addsd 208(%rsp), %xmm14
    movsd %xmm8, %xmm15
    addsd 216(%rsp), %xmm15
    comisd %xmm15, %xmm14
    jae .sr_is_left
    movsd %xmm15, %xmm14
.sr_is_left:
    movsd %xmm14, 232(%rsp)
    
    # Compute u2L and u2R
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    # xmm14 = u2L
    
    movsd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm9, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm15
    movsd %xmm10, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm15
    # xmm15 = u2R
    
    # Compute UL
    movsd %xmm0, (%rsp)
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 8(%rsp)
    movsd %xmm0, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 16(%rsp)
    movsd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, 24(%rsp)
    movsd %xmm14, %xmm12
    mulsd %xmm0, %xmm12
    mulsd $0x3fe0000000000000, %xmm12  # 0.5 as immediate (movabs)
    addsd %xmm6, %xmm12
    movsd %xmm12, 32(%rsp)
    
    # Compute UR
    movsd %xmm7, 40(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 48(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, 56(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 64(%rsp)
    movsd %xmm15, %xmm12
    mulsd %xmm7, %xmm12
    mulsd $0x3fe0000000000000, %xmm12  # 0.5
    addsd %xmm13, %xmm12
    movsd %xmm12, 72(%rsp)
    
    # Compute FL
    movsd 8(%rsp), %xmm12
    movsd %xmm12, 80(%rsp)
    movsd 8(%rsp), %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm4, %xmm12
    movsd %xmm12, 88(%rsp)
    movsd 8(%rsp), %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 96(%rsp)
    movsd 8(%rsp), %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, 104(%rsp)
    movsd 32(%rsp), %xmm12
    addsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 112(%rsp)
    
    # Compute FR
    movsd 48(%rsp), %xmm12
    movsd %xmm12, 120(%rsp)
    movsd 48(%rsp), %xmm12
    mulsd %xmm8, %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, 128(%rsp)
    movsd 48(%rsp), %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, 136(%rsp)
    movsd 48(%rsp), %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 144(%rsp)
    movsd 72(%rsp), %xmm12
    addsd %xmm11, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 152(%rsp)
    
    # Check hybrid and shock
    testq %r8, %r8
    jz .standard_solver
    
    movq (%rcx, %r10, 8), %rax
    testq %rax, %rax
    jnz .hybrid_path
    movq 8(%rcx, %r10, 8), %rax
    testq %rax, %rax
    jz .standard_solver
    
.hybrid_path:
    movsd 224(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jg .hybrid_use_fl
    
    movsd 232(%rsp), %xmm14
    comisd %xmm15, %xmm14
    jl .hybrid_use_fr
    
    # Hybrid mixed case
    movq %r10, %rax
    imulq $40, %rax
    
    movsd 232(%rsp), %xmm14
    subsd 224(%rsp), %xmm14
    
    xorl %rbx, %rbx
.hybrid_flux_loop:
    cmpq $5, %rbx
    jge .next_face
    
    movsd 80(%rsp, %rbx, 8), %xmm0
    movsd 120(%rsp, %rbx, 8), %xmm1
    movsd (%rsp, %rbx, 8), %xmm2
    movsd 40(%rsp, %rbx, 8), %xmm3
    
    movsd 232(%rsp), %xmm4
    mulsd %xmm0, %xmm4
    
    movsd 224(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm4
    
    movsd %xmm3, %xmm5
    subsd %xmm2, %xmm5
    
    movsd 232(%rsp), %xmm6
    mulsd 224(%rsp), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    divsd %xmm14, %xmm4
    movsd %xmm4, (%r9, %rax, %rbx, 8)
    
    incq %rbx
    jmp .hybrid_flux_loop
    
.hybrid_use_fl:
    movq %r10, %rax
    imulq $40, %rax
    xorl %rbx, %rbx
.hybrid_copy_fl:
    cmpq $5, %rbx
    jge .next_face
    movsd 80(%rsp, %rbx, 8), %xmm14
    movsd %xmm14, (%r9, %rax, %rbx, 8)
    incq %rbx
    jmp .hybrid_copy_fl
    
.hybrid_use_fr:
    movq %r10, %rax
    imulq $40, %rax
    xorl %rbx, %rbx
.hybrid_copy_fr:
    cmpq $5, %rbx
    jge .next_face
    movsd 120(%rsp, %rbx, 8), %xmm14
    movsd %xmm14, (%r9, %rax, %rbx, 8)
    incq %rbx
    jmp .hybrid_copy_fr
    
.standard_solver:
    movsd 224(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jge .use_fl_standard
    
    # Compute qs
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd 232(%rsp), %xmm12
    subsd %xmm8, %xmm12
    mulsd %xmm14, %xmm12
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd 224(%rsp), %xmm13
    subsd %xmm1, %xmm13
    mulsd %xmm14, %xmm13
    
    subsd %xmm13, %xmm12
    addsd %xmm4, %xmm12
    subsd %xmm11, %xmm12
    
    movsd %xmm7, %xmm14
    movsd 232(%rsp), %xmm13
    subsd %xmm8, %xmm13
    mulsd %xmm14, %xmm13
    
    movsd %xmm0, %xmm14
    movsd 224(%rsp), %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm14, %xmm15
    
    subsd %xmm15, %xmm13
    divsd %xmm13, %xmm12
    movsd %xmm12, 240(%rsp)
    
    # Compute ps
    movsd %xmm0, %xmm14
    movsd 224(%rsp), %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm14, %xmm15
    movsd 240(%rsp), %xmm14
    subsd %xmm1, %xmm14
    mulsd %xmm15, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, 248(%rsp)
    
    # Compute nL, dL, nR, dR
    movsd 224(%rsp), %xmm14
    subsd %xmm1, %xmm14
    movsd %xmm14, 256(%rsp)
    
    movsd 224(%rsp), %xmm14
    subsd 240(%rsp), %xmm14
    movsd %xmm14, 264(%rsp)
    
    movsd 232(%rsp), %xmm14
    subsd %xmm8, %xmm14
    movsd %xmm14, 272(%rsp)
    
    movsd 232(%rsp), %xmm14
    subsd 240(%rsp), %xmm14
    movsd %xmm14, 280(%rsp)
    
    # Check qs >= 0
    movsd 240(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jge .riemann_left
    
    movsd 232(%rsp), %xmm14
    comisd %xmm15, %xmm14
    jge .riemann_right
    
    # Use FR
    movq %r10, %rax
    imulq $40, %rax
    xorl %rbx, %rbx
.copy_fr_riemann:
    cmpq $5, %rbx
    jge .next_face
    movsd 120(%rsp, %rbx, 8), %xmm14
    movsd %xmm14, (%r9, %rax, %rbx, 8)
    incq %rbx
    jmp .copy_fr_riemann
    
.riemann_left:
    movsd 224(%rsp), %xmm12
    movsd %xmm12, 288(%rsp)
    
    movsd (%rsp), %xmm14
    movsd 256(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 264(%rsp), %xmm14
    movsd %xmm14, 160(%rsp)
    
    movsd 160(%rsp), %xmm14
    mulsd 240(%rsp), %xmm14
    movsd %xmm14, 168(%rsp)
    
    movsd 16(%rsp), %xmm14
    movsd 256(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 264(%rsp), %xmm14
    movsd %xmm14, 176(%rsp)
    
    movsd 24(%rsp), %xmm14
    movsd 256(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 264(%rsp), %xmm14
    movsd %xmm14, 184(%rsp)
    
    movsd 32(%rsp), %xmm14
    movsd 256(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 264(%rsp), %xmm14
    
    movsd 248(%rsp), %xmm15
    mulsd 240(%rsp), %xmm15
    movsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    subsd %xmm12, %xmm15
    divsd 264(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, 192(%rsp)
    
    movq %r10, %rax
    imulq $40, %rax
    movsd 288(%rsp), %xmm12
    
    xorl %rbx, %rbx
.riemann_left_flux:
    cmpq $5, %rbx
    jge .next_face
    
    movsd 80(%rsp, %rbx, 8), %xmm14
    movsd 160(%rsp, %rbx, 8), %xmm15
    movsd (%rsp, %rbx, 8), %xmm13
    subsd %xmm13, %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, (%r9, %rax, %rbx, 8)
    
    incq %rbx
    jmp .riemann_left_flux
    
.riemann_right:
    movsd 232(%rsp), %xmm12
    movsd %xmm12, 288(%rsp)
    
    movsd 40(%rsp), %xmm14
    movsd 272(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 280(%rsp), %xmm14
    movsd %xmm14, 160(%rsp)
    
    movsd 160(%rsp), %xmm14
    mulsd 240(%rsp), %xmm14
    movsd %xmm14, 168(%rsp)
    
    movsd 56(%rsp), %xmm14
    movsd 272(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 280(%rsp), %xmm14
    movsd %xmm14, 176(%rsp)
    
    movsd 64(%rsp), %xmm14
    movsd 272(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 280(%rsp), %xmm14
    movsd %xmm14, 184(%rsp)
    
    movsd 72(%rsp), %xmm14
    movsd 272(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 280(%rsp), %xmm14
    
    movsd 248(%rsp), %xmm15
    mulsd 240(%rsp), %xmm15
    movsd %xmm11, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm15
    divsd 280(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, 192(%rsp)
    
    movq %r10, %rax
    imulq $40, %rax
    movsd 288(%rsp), %xmm12
    
    xorl %rbx, %rbx
.riemann_right_flux:
    cmpq $5, %rbx
    jge .next_face
    
    movsd 120(%rsp, %rbx, 8), %xmm14
    movsd 160(%rsp, %rbx, 8), %xmm15
    movsd 40(%rsp, %rbx, 8), %xmm13
    subsd %xmm13, %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, (%r9, %rax, %rbx, 8)
    
    incq %rbx
    jmp .riemann_right_flux
    
.use_fl_standard:
    movq %r10, %rax
    imulq $40, %rax
    xorl %rbx, %rbx
.copy_fl_standard:
    cmpq $5, %rbx
    jge .next_face
    movsd 80(%rsp, %rbx, 8), %xmm14
    movsd %xmm14, (%r9, %rax, %rbx, 8)
    incq %rbx
    jmp .copy_fl_standard
    
.next_face:
    incq %r10
    jmp .loop_faces
    
.done:
    addq $400, %rsp
    ret
