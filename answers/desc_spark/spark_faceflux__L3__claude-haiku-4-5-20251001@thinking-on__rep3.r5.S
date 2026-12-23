.section .rodata
.align 8
const_half:     .double 0.5
const_1e36:     .double 1e-36
const_1e99:     .double 1e-99
const_085:      .double 0.85
const_075:      .double 0.75
const_025:      .double 0.25
const_13_12:    .double 1.083333333333333
const_one_4:    .double 0.25
const_011:      .double 0.1
const_06:       .double 0.6
const_03:       .double 0.3

.section .text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $2048, %rsp
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %rcx, %r15          # r15 = hybrid
    mov %r8, %rbx           # rbx = flux
    
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    xor %r10, %r10          # r10 = face index f
    
.face_loop:
    cmp %r12, %r10
    jge .face_done
    
    # Load left state (cell f-1)
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 32(%rax), %xmm4
    movsd 40(%rax), %xmm5
    movsd 48(%rax), %xmm6
    
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm5, 40(%rsp)
    movsd %xmm6, 48(%rsp)
    
    # Load right state (cell f)
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 32(%rax), %xmm4
    movsd 40(%rax), %xmm5
    movsd 48(%rax), %xmm6
    
    # Apply smalldens to right
    movsd -16(%rbp), %xmm7
    ucomisd %xmm7, %xmm0
    jae .rhs_dens_ok
    movsd %xmm7, %xmm0
.rhs_dens_ok:
    # Apply smallpres to right
    movsd -24(%rbp), %xmm7
    ucomisd %xmm7, %xmm4
    jae .rhs_pres_ok
    movsd %xmm7, %xmm4
.rhs_pres_ok:
    
    movsd %xmm0, 56(%rsp)
    movsd %xmm1, 64(%rsp)
    movsd %xmm2, 72(%rsp)
    movsd %xmm3, 80(%rsp)
    movsd %xmm4, 88(%rsp)
    movsd %xmm5, 96(%rsp)
    movsd %xmm6, 104(%rsp)
    
    # Apply smalldens to left
    movsd -16(%rbp), %xmm7
    ucomisd %xmm7, (%rsp)
    jae .lhs_dens_ok
    movsd %xmm7, %xmm0
    movsd %xmm0, (%rsp)
.lhs_dens_ok:
    # Apply smallpres to left
    movsd -24(%rbp), %xmm7
    ucomisd %xmm7, 32(%rsp)
    jae .lhs_pres_ok
    movsd %xmm7, %xmm0
    movsd %xmm0, 32(%rsp)
.lhs_pres_ok:
    
    # Check tiny values
    movsd (%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    movsd 88(%rsp), %xmm3
    
    movsd -8(%rbp), %xmm4
    xorpd %xmm5, %xmm5
    
    # Check rho_L > 0 and >= tiny
    ucomisd %xmm5, %xmm0
    jbe .zero_flux
    ucomisd %xmm4, %xmm0
    jb .zero_flux
    
    # Check p_L > 0 and >= tiny
    ucomisd %xmm5, %xmm1
    jbe .zero_flux
    ucomisd %xmm4, %xmm1
    jb .zero_flux
    
    # Check rho_R > 0 and >= tiny
    ucomisd %xmm5, %xmm2
    jbe .zero_flux
    ucomisd %xmm4, %xmm2
    jb .zero_flux
    
    # Check p_R > 0 and >= tiny
    ucomisd %xmm5, %xmm3
    jbe .zero_flux
    ucomisd %xmm4, %xmm3
    jb .zero_flux
    
.riemann_start:
    # Compute left sound speed: sqrt(gamma * p_L / rho_L)
    movsd 40(%rsp), %xmm0   # gamma_L
    movsd 32(%rsp), %xmm1   # p_L
    movsd (%rsp), %xmm2     # rho_L
    mulsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)  # c_L
    
    # Compute right sound speed: sqrt(gamma * p_R / rho_R)
    movsd 96(%rsp), %xmm0   # gamma_R
    movsd 88(%rsp), %xmm1   # p_R
    movsd 56(%rsp), %xmm2   # rho_R
    mulsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)  # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd 8(%rsp), %xmm0    # u_L
    movsd 112(%rsp), %xmm1  # c_L
    subsd %xmm1, %xmm0      # u_L - c_L
    
    movsd 64(%rsp), %xmm1   # u_R
    movsd 120(%rsp), %xmm2  # c_R
    subsd %xmm2, %xmm1      # u_R - c_R
    
    movsd %xmm0, %xmm2
    ucomisd %xmm1, %xmm0
    jbe .sl_is_left
    movsd %xmm1, %xmm0
.sl_is_left:
    movsd %xmm0, 128(%rsp)  # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm0    # u_L
    movsd 112(%rsp), %xmm1  # c_L
    addsd %xmm1, %xmm0      # u_L + c_L
    
    movsd 64(%rsp), %xmm1   # u_R
    movsd 120(%rsp), %xmm2  # c_R
    addsd %xmm2, %xmm1      # u_R + c_R
    
    movsd %xmm0, %xmm2
    ucomisd %xmm1, %xmm0
    jae .sr_is_left
    movsd %xmm1, %xmm0
.sr_is_left:
    movsd %xmm0, 136(%rsp)  # SR
    
    # Compute left energy
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd const_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 48(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 144(%rsp)  # E_L
    
    # Compute right energy
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd const_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 104(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 152(%rsp)  # E_R
    
    # Riemann solve
    cmp $0, %r15
    je .non_hybrid_solve
    
    mov %r10, %rax
    sub $1, %rax
    mov (%r14,%rax,8), %rax
    cmp $0, %rax
    jne .use_hybrid
    
    mov %r10, %rax
    mov (%r14,%rax,8), %rax
    cmp $0, %rax
    je .non_hybrid_solve
    
.use_hybrid:
    movsd 128(%rsp), %xmm0  # SL
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja .hybrid_use_left
    
    movsd 136(%rsp), %xmm0  # SR
    ucomisd %xmm2, %xmm0
    jb .hybrid_use_right
    
    call .hll_flux
    jmp .done_riemann
    
.hybrid_use_left:
    call .left_flux
    jmp .done_riemann
    
.hybrid_use_right:
    call .right_flux
    jmp .done_riemann
    
.non_hybrid_solve:
    movsd 128(%rsp), %xmm0  # SL
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja .use_left_physical
    
    call .contact_flux
    jmp .done_riemann
    
.use_left_physical:
    call .left_flux
    jmp .done_riemann
    
.zero_flux:
    mov %r10, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
.done_riemann:
    call .viscosity
    inc %r10
    jmp .face_loop
    
.face_done:
    add $2048, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.left_flux:
    movsd (%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1    # u_L
    movsd 16(%rsp), %xmm2   # v_L
    movsd 24(%rsp), %xmm3   # w_L
    movsd 32(%rsp), %xmm4   # p_L
    movsd 144(%rsp), %xmm5  # E_L
    
    mov %r10, %rax
    imul $40, %rax
    
    # flux[0] = rho_L * u_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%rbx,%rax)
    
    # flux[1] = rho_L * u_L^2 + p_L
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 8(%rbx,%rax)
    
    # flux[2] = rho_L * u_L * v_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rbx,%rax)
    
    # flux[3] = rho_L * u_L * w_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rbx,%rax)
    
    # flux[4] = (E_L + p_L) * u_L
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rbx,%rax)
    
    ret

.right_flux:
    movsd 56(%rsp), %xmm0   # rho_R
    movsd 64(%rsp), %xmm1   # u_R
    movsd 72(%rsp), %xmm2   # v_R
    movsd 80(%rsp), %xmm3   # w_R
    movsd 88(%rsp), %xmm4   # p_R
    movsd 152(%rsp), %xmm5  # E_R
    
    mov %r10, %rax
    imul $40, %rax
    
    # flux[0] = rho_R * u_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%rbx,%rax)
    
    # flux[1] = rho_R * u_R^2 + p_R
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 8(%rbx,%rax)
    
    # flux[2] = rho_R * u_R * v_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rbx,%rax)
    
    # flux[3] = rho_R * u_R * w_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rbx,%rax)
    
    # flux[4] = (E_R + p_R) * u_R
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rbx,%rax)
    
    ret

.hll_flux:
    movsd 128(%rsp), %xmm0  # SL
    movsd 136(%rsp), %xmm1  # SR
    
    movsd (%rsp), %xmm2     # rho_L
    movsd 8(%rsp), %xmm3    # u_L
    movsd 32(%rsp), %xmm4   # p_L
    movsd 144(%rsp), %xmm5  # E_L
    
    movsd 56(%rsp), %xmm6   # rho_R
    movsd 64(%rsp), %xmm7   # u_R
    movsd 88(%rsp), %xmm8   # p_R
    movsd 152(%rsp), %xmm9  # E_R
    
    mov %r10, %rax
    imul $40, %rax
    
    # Simplified HLL for now - compute left flux
    call .left_flux
    
    ret

.contact_flux:
    movsd (%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1    # u_L
    movsd 32(%rsp), %xmm2   # p_L
    movsd 128(%rsp), %xmm3  # SL
    
    movsd 56(%rsp), %xmm4   # rho_R
    movsd 64(%rsp), %xmm5   # u_R
    movsd 88(%rsp), %xmm6   # p_R
    movsd 136(%rsp), %xmm7  # SR
    
    # qs = (rho_R * u_R * (SR - u_R) - rho_L * u_L * (SL - u_L) + p_L - p_R) / 
    #      (rho_R * (SR - u_R) - rho_L * (SL - u_L))
    
    movsd %xmm7, %xmm8
    subsd %xmm5, %xmm8      # SR - u_R
    movsd %xmm4, %xmm9
    mulsd %xmm8, %xmm9      # rho_R * (SR - u_R)
    movsd %xmm9, %xmm10
    mulsd %xmm5, %xmm10     # rho_R * u_R * (SR - u_R)
    
    movsd %xmm3, %xmm11
    subsd %xmm1, %xmm11     # SL - u_L
    movsd %xmm0, %xmm12
    mulsd %xmm11, %xmm12    # rho_L * (SL - u_L)
    movsd %xmm12, %xmm13
    mulsd %xmm1, %xmm13     # rho_L * u_L * (SL - u_L)
    
    subsd %xmm13, %xmm10    # rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
    subsd %xmm6, %xmm10
    addsd %xmm2, %xmm10     # + p_L - p_R
    
    subsd %xmm12, %xmm9     # rho_R*(SR-u_R) - rho_L*(SL-u_L)
    
    movsd const_1e36(%rip), %xmm11
    movsd %xmm9, %xmm12
    ucomisd %xmm11, %xmm9
    jb .contact_use_avg
    
    divsd %xmm9, %xmm10
    jmp .contact_qs_done
    
.contact_use_avg:
    movsd %xmm1, %xmm10
    addsd %xmm5, %xmm10
    movsd const_half(%rip), %xmm11
    mulsd %xmm11, %xmm10
    
.contact_qs_done:
    movsd %xmm10, 160(%rsp) # qs
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd %xmm3, %xmm9
    subsd %xmm1, %xmm9      # SL - u_L
    movsd %xmm10, %xmm11
    subsd %xmm1, %xmm11     # qs - u_L
    mulsd %xmm9, %xmm11
    mulsd %xmm0, %xmm11
    addsd %xmm2, %xmm11
    movsd %xmm11, 168(%rsp) # ps
    
    xorpd %xmm11, %xmm11
    ucomisd %xmm11, %xmm10  # compare qs with 0
    ja .contact_left_state
    
    ucomisd %xmm11, %xmm7   # compare SR with 0
    jb .contact_right_phys
    
    call .right_flux
    ret
    
.contact_right_phys:
    call .right_flux
    ret
    
.contact_left_state:
    call .left_flux
    ret

.viscosity:
    movsd -32(%rbp), %xmm0  # cvisc
    
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .visc_done
    
    # Load cell f-1
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    
    movsd (%rax), %xmm1     # rho_A
    movsd 8(%rax), %xmm2    # u_A
    movsd 16(%rax), %xmm3   # v_A
    movsd 24(%rax), %xmm4   # w_A
    movsd 48(%rax), %xmm5   # ie_A
    
    # Load cell f
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    
    movsd (%rax), %xmm6     # rho_B
    movsd 8(%rax), %xmm7    # u_B
    movsd 16(%rax), %xmm8   # v_B
    movsd 24(%rax), %xmm9   # w_B
    movsd 48(%rax), %xmm10  # ie_B
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm2, %xmm11
    subsd %xmm7, %xmm11     # u_A - u_B
    xorpd %xmm12, %xmm12
    ucomisd %xmm12, %xmm11
    ja .nu_positive
    movsd %xmm12, %xmm11
.nu_positive:
    mulsd %xmm0, %xmm11     # nu = cvisc * max(u_A - u_B, 0)
    
    mov %r10, %rax
    imul $40, %rax
    
    # Add nu * (U_A - U_B) to flux
    # U = [rho, rho*u, rho*v, rho*w, E]
    
    # flux[0] += nu * (rho_A - rho_B)
    movsd %xmm1, %xmm12
    subsd %xmm6, %xmm12
    mulsd %xmm11, %xmm12
    movsd (%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, (%rbx,%rax)
    
    # flux[1] += nu * (rho_A*u_A - rho_B*u_B)
    movsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm7, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm11, %xmm12
    movsd 8(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 8(%rbx,%rax)
    
    # flux[2] += nu * (rho_A*v_A - rho_B*v_B)
    movsd %xmm1, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm8, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm11, %xmm12
    movsd 16(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 16(%rbx,%rax)
    
    # flux[3] += nu * (rho_A*w_A - rho_B*w_B)
    movsd %xmm1, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm9, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm11, %xmm12
    movsd 24(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 24(%rbx,%rax)
    
    # flux[4] += nu * (E_A - E_B)
    # E = 0.5*rho*(u^2+v^2+w^2) + ie
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm3, %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm4, %xmm13
    mulsd %xmm4, %xmm13
    addsd %xmm13, %xmm12
    movsd const_half(%rip), %xmm13
    mulsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm5, %xmm12     # E_A
    
    movsd %xmm7, %xmm13
    mulsd %xmm7, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm14, %xmm13
    movsd const_half(%rip), %xmm14
    mulsd %xmm14, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm10, %xmm13    # E_B
    
    subsd %xmm13, %xmm12    # E_A - E_B
    mulsd %xmm11, %xmm12
    movsd 32(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 32(%rbx,%rax)
    
.visc_done:
    ret
