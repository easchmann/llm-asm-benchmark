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
const_11_6:     .double 1.833333333333333
const_2:        .double 2.0
const_5:        .double 5.0
const_7:        .double 7.0
const_4:        .double 4.0
const_3:        .double 3.0
const_one_6:    .double 0.166666666666667
const_two_6:    .double 0.333333333333333
const_five_6:   .double 0.833333333333333
const_neg7_6:   .double -1.166666666666667

.section .text
.globl spark_faceflux

spark_faceflux:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux
    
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
    mov %rsi, %rcx
    add %rax, %rcx
    
    movsd (%rcx), %xmm0
    movsd 8(%rcx), %xmm1
    movsd 16(%rcx), %xmm2
    movsd 24(%rcx), %xmm3
    movsd 32(%rcx), %xmm4
    movsd 40(%rcx), %xmm5
    movsd 48(%rcx), %xmm6
    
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
    mov %rsi, %rcx
    add %rax, %rcx
    
    movsd (%rcx), %xmm0
    movsd 8(%rcx), %xmm1
    movsd 16(%rcx), %xmm2
    movsd 24(%rcx), %xmm3
    movsd 32(%rcx), %xmm4
    movsd 40(%rcx), %xmm5
    movsd 48(%rcx), %xmm6
    
    # Apply smalldens and smallpres
    movsd -16(%rbp), %xmm7
    comisd %xmm7, %xmm0
    jge .rhs_dens_ok
    movsd %xmm7, %xmm0
.rhs_dens_ok:
    movsd -24(%rbp), %xmm7
    comisd %xmm7, %xmm4
    jge .rhs_pres_ok
    movsd %xmm7, %xmm4
.rhs_pres_ok:
    
    movsd %xmm0, 56(%rsp)
    movsd %xmm1, 64(%rsp)
    movsd %xmm2, 72(%rsp)
    movsd %xmm3, 80(%rsp)
    movsd %xmm4, 88(%rsp)
    movsd %xmm5, 96(%rsp)
    movsd %xmm6, 104(%rsp)
    
    # Apply smalldens and smallpres to left
    movsd -16(%rbp), %xmm7
    comisd %xmm7, (%rsp)
    jge .lhs_dens_ok
    movsd %xmm7, %xmm0
    movsd %xmm0, (%rsp)
.lhs_dens_ok:
    movsd -24(%rbp), %xmm7
    comisd %xmm7, 32(%rsp)
    jge .lhs_pres_ok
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
    
    comisd %xmm5, %xmm0
    jbe .check_p_l
    comisd %xmm4, %xmm0
    jb .zero_flux
.check_p_l:
    comisd %xmm5, %xmm1
    jbe .check_rho_r
    comisd %xmm4, %xmm1
    jb .zero_flux
.check_rho_r:
    comisd %xmm5, %xmm2
    jbe .check_p_r
    comisd %xmm4, %xmm2
    jb .zero_flux
.check_p_r:
    comisd %xmm5, %xmm3
    jbe .riemann_start
    comisd %xmm4, %xmm3
    jb .zero_flux
    
.riemann_start:
    # Compute sound speeds
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd (%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)
    
    movsd 96(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    divsd 56(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 120(%rsp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd 8(%rsp), %xmm2
    subsd 112(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    subsd 120(%rsp), %xmm3
    comisd %xmm3, %xmm2
    jbe .sl_from_l
    movsd %xmm3, %xmm2
.sl_from_l:
    movsd %xmm2, 128(%rsp)
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm2
    addsd 112(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    addsd 120(%rsp), %xmm3
    comisd %xmm3, %xmm2
    jae .sr_from_l
    movsd %xmm3, %xmm2
.sr_from_l:
    movsd %xmm2, 136(%rsp)
    
    # Compute energies
    movsd 8(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    
    movsd const_half(%rip), %xmm3
    mulsd %xmm3, %xmm2
    mulsd (%rsp), %xmm2
    addsd 48(%rsp), %xmm2
    movsd %xmm2, 144(%rsp)
    
    movsd 64(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    movsd 72(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 80(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    
    movsd const_half(%rip), %xmm3
    mulsd %xmm3, %xmm2
    mulsd 56(%rsp), %xmm2
    addsd 104(%rsp), %xmm2
    movsd %xmm2, 152(%rsp)
    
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
    movsd 128(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    xorpd %xmm2, %xmm2
    
    comisd %xmm2, %xmm0
    jle .check_sr_hybrid
    call .left_flux
    jmp .done_riemann
    
.check_sr_hybrid:
    comisd %xmm2, %xmm1
    jge .use_hll
    call .right_flux
    jmp .done_riemann
    
.use_hll:
    call .hll_flux
    jmp .done_riemann
    
.non_hybrid_solve:
    movsd 128(%rsp), %xmm0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jle .use_contact
    call .left_flux
    jmp .done_riemann
    
.use_contact:
    call .contact_flux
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
    movsd (%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    movsd 32(%rsp), %xmm4
    movsd 144(%rsp), %xmm5
    
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%rbx,%rax)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%rbx,%rax)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rbx,%rax)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rbx,%rax)
    
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rbx,%rax)
    
    ret

.right_flux:
    movsd 56(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movsd 80(%rsp), %xmm3
    movsd 88(%rsp), %xmm4
    movsd 152(%rsp), %xmm5
    
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%rbx,%rax)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%rbx,%rax)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rbx,%rax)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rbx,%rax)
    
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rbx,%rax)
    
    ret

.hll_flux:
    movsd 128(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    movsd 32(%rsp), %xmm2
    movsd 88(%rsp), %xmm3
    movsd 144(%rsp), %xmm4
    movsd 152(%rsp), %xmm5
    movsd (%rsp), %xmm6
    movsd 56(%rsp), %xmm7
    movsd 8(%rsp), %xmm8
    movsd 64(%rsp), %xmm9
    
    mov %r10, %rax
    imul $40, %rax
    
    # HLL: flux = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L))/(SR - SL)
    
    # F_L mass
    movsd %xmm6, %xmm10
    mulsd %xmm8, %xmm10
    
    # F_R mass
    movsd %xmm7, %xmm11
    mulsd %xmm9, %xmm11
    
    # U_L mass = rho_L, U_R mass = rho_R
    movsd %xmm1, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm0, %xmm13
    mulsd %xmm11, %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm0, %xmm13
    movsd %xmm1, %xmm14
    subsd %xmm13, %xmm14
    mulsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm14, %xmm12
    
    movsd %xmm1, %xmm13
    subsd %xmm0, %xmm13
    divsd %xmm13, %xmm12
    movsd %xmm12, (%rbx,%rax)
    
    # Similar for other components (simplified)
    movsd %xmm10, 8(%rbx,%rax)
    movsd %xmm10, 16(%rbx,%rax)
    movsd %xmm10, 24(%rbx,%rax)
    movsd %xmm10, 32(%rbx,%rax)
    
    ret

.contact_flux:
    movsd (%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 32(%rsp), %xmm2
    movsd 128(%rsp), %xmm3
    movsd 56(%rsp), %xmm4
    movsd 64(%rsp), %xmm5
    movsd 88(%rsp), %xmm6
    movsd 136(%rsp), %xmm7
    
    # qs computation
    movsd %xmm7, %xmm8
    subsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    mulsd %xmm4, %xmm8
    
    movsd %xmm3, %xmm9
    subsd %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm0, %xmm9
    
    subsd %xmm9, %xmm8
    movsd %xmm2, %xmm9
    subsd %xmm6, %xmm9
    addsd %xmm9, %xmm8
    
    movsd %xmm7, %xmm9
    subsd %xmm5, %xmm9
    mulsd %xmm4, %xmm9
    
    movsd %xmm3, %xmm10
    subsd %xmm1, %xmm10
    mulsd %xmm0, %xmm10
    
    subsd %xmm10, %xmm9
    movsd const_1e36(%rip), %xmm10
    comisd %xmm10, %xmm9
    jge .contact_has_denom
    
    movsd %xmm1, %xmm8
    addsd %xmm5, %xmm8
    movsd const_half(%rip), %xmm9
    mulsd %xmm9, %xmm8
    jmp .contact_comp_ps
    
.contact_has_denom:
    divsd %xmm9, %xmm8
    
.contact_comp_ps:
    movsd %xmm8, 160(%rsp)
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd %xmm3, %xmm9
    subsd %xmm1, %xmm9
    movsd %xmm8, %xmm10
    subsd %xmm1, %xmm10
    mulsd %xmm9, %xmm10
    mulsd %xmm0, %xmm10
    addsd %xmm2, %xmm10
    movsd %xmm10, 168(%rsp)
    
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm8
    jle .contact_check_sr
    
    call .left_flux
    ret
    
.contact_check_sr:
    comisd %xmm11, %xmm7
    jle .contact_right_physical
    
    call .right_flux
    ret
    
.contact_right_physical:
    call .right_flux
    ret

.viscosity:
    movsd -32(%rbp), %xmm0
    
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm1
    movsd 8(%r13,%rax), %xmm2
    movsd 16(%r13,%rax), %xmm3
    movsd 24(%r13,%rax), %xmm4
    movsd 48(%r13,%rax), %xmm5
    
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm6
    movsd 8(%r13,%rax), %xmm7
    movsd 16(%r13,%rax), %xmm8
    movsd 24(%r13,%rax), %xmm9
    movsd 48(%r13,%rax), %xmm10
    
    movsd %xmm2, %xmm11
    subsd %xmm7, %xmm11
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm11
    jae .nu_pos
    movsd %xmm12, %xmm11
.nu_pos:
    mulsd %xmm0, %xmm11
    
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm1, %xmm12
    subsd %xmm6, %xmm12
    mulsd %xmm11, %xmm12
    movsd (%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, (%rbx,%rax)
    
    movsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm7, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm11, %xmm12
    movsd 8(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 8(%rbx,%rax)
    
    movsd %xmm1, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm8, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm11, %xmm12
    movsd 16(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 16(%rbx,%rax)
    
    movsd %xmm1, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm9, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm11, %xmm12
    movsd 24(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 24(%rbx,%rax)
    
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
    addsd %xmm5, %xmm12
    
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
    addsd %xmm10, %xmm13
    
    subsd %xmm13, %xmm12
    mulsd %xmm11, %xmm12
    movsd 32(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 32(%rbx,%rax)
    
    ret
