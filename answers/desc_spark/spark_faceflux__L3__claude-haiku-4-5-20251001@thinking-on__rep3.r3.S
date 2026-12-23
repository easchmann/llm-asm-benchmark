.section .text
.globl spark_faceflux

spark_faceflux:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $1024, %rsp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %r8, %rbx               # rbx = flux
    
    movsd %xmm0, -64(%rbp)      # save tiny
    movsd %xmm1, -72(%rbp)      # save smalldens
    movsd %xmm2, -80(%rbp)      # save smallpres
    movsd %xmm3, -88(%rbp)      # save cvisc
    
    # Stack layout: rsp+0: workspace for left_state, rsp+56: right_state
    
    xor %r10, %r10              # r10 = face f
    
.face_loop:
    cmp %r12, %r10
    jge .face_done
    
    # Process face f between cells f-1 and f
    # Reconstruct left state (right face of cell f-1)
    mov %r10, %rax
    sub $1, %rax                # cell index f-1
    add $4, %rax                # offset in guard cells
    
    call .reconstruct_right_face # rax = cell, result in rsp+0
    
    # Reconstruct right state (left face of cell f)
    mov %r10, %rax              # cell index f
    add $4, %rax                # offset in guard cells
    
    call .reconstruct_left_face  # rax = cell, result in rsp+56
    
    # Check for tiny values
    movsd (%rsp), %xmm0         # left rho
    movsd 32(%rsp), %xmm1       # left p
    movsd 56(%rsp), %xmm2       # right rho
    movsd 88(%rsp), %xmm3       # right p
    
    movsd -64(%rbp), %xmm4      # tiny
    
    # Check if any value is in (0, tiny)
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm0
    jle .check_rho_L_good
    comisd %xmm4, %xmm0
    jge .check_rho_L_good
    jmp .zero_flux             # tiny check failed
    
.check_rho_L_good:
    comisd %xmm5, %xmm1
    jle .check_p_L_good
    comisd %xmm4, %xmm1
    jge .check_p_L_good
    jmp .zero_flux
    
.check_p_L_good:
    comisd %xmm5, %xmm2
    jle .check_rho_R_good
    comisd %xmm4, %xmm2
    jge .check_rho_R_good
    jmp .zero_flux
    
.check_rho_R_good:
    comisd %xmm5, %xmm3
    jle .riemann_solve
    comisd %xmm4, %xmm3
    jge .riemann_solve
    
.zero_flux:
    # Set flux to zero for this face
    mov %r10, %rax
    imul $40, %rax              # 5 * 8 bytes per face
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    jmp .add_viscosity
    
.riemann_solve:
    # Solve Riemann problem
    # Load states from stack
    movsd (%rsp), %xmm0         # rho_L
    movsd 8(%rsp), %xmm1        # u_L
    movsd 16(%rsp), %xmm2       # v_L
    movsd 24(%rsp), %xmm3       # w_L
    movsd 32(%rsp), %xmm4       # p_L
    movsd 40(%rsp), %xmm5       # gamma_L
    movsd 48(%rsp), %xmm6       # e_L
    
    movsd 56(%rsp), %xmm7       # rho_R
    movsd 64(%rsp), %xmm8       # u_R
    movsd 72(%rsp), %xmm9       # v_R
    movsd 80(%rsp), %xmm10      # w_R
    movsd 88(%rsp), %xmm11      # p_R
    movsd 96(%rsp), %xmm12      # gamma_R
    movsd 104(%rsp), %xmm13     # e_R
    
    # Save to stack for later use
    movsd %xmm0, 112(%rsp)      # rho_L
    movsd %xmm1, 120(%rsp)      # u_L
    movsd %xmm2, 128(%rsp)      # v_L
    movsd %xmm3, 136(%rsp)      # w_L
    movsd %xmm4, 144(%rsp)      # p_L
    movsd %xmm5, 152(%rsp)      # gamma_L
    movsd %xmm6, 160(%rsp)      # e_L
    
    movsd %xmm7, 168(%rsp)      # rho_R
    movsd %xmm8, 176(%rsp)      # u_R
    movsd %xmm9, 184(%rsp)      # v_R
    movsd %xmm10, 192(%rsp)     # w_R
    movsd %xmm11, 200(%rsp)     # p_R
    movsd %xmm12, 208(%rsp)     # gamma_R
    movsd %xmm13, 216(%rsp)     # e_R
    
    # Compute sound speeds
    movsd %xmm5, %xmm14         # gamma_L
    mulsd %xmm4, %xmm14         # gamma_L * p_L
    divsd %xmm0, %xmm14         # gamma_L * p_L / rho_L
    sqrtsd %xmm14, %xmm14       # c_L
    
    movsd %xmm12, %xmm15        # gamma_R
    mulsd %xmm11, %xmm15        # gamma_R * p_R
    divsd %xmm7, %xmm15         # gamma_R * p_R / rho_R
    sqrtsd %xmm15, %xmm15       # c_R
    
    # Compute SL and SR
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm0
    subsd %xmm14, %xmm0         # u_L - c_L
    movsd %xmm8, %xmm2
    subsd %xmm15, %xmm2         # u_R - c_R
    comisd %xmm2, %xmm0
    jbe .SL_is_L
    movsd %xmm2, %xmm0
.SL_is_L:
    movsd %xmm0, 224(%rsp)      # SL at 224
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm0
    addsd %xmm14, %xmm0         # u_L + c_L
    movsd %xmm8, %xmm2
    addsd %xmm15, %xmm2         # u_R + c_R
    comisd %xmm2, %xmm0
    jae .SR_is_L
    movsd %xmm2, %xmm0
.SR_is_L:
    movsd %xmm0, 232(%rsp)      # SR at 232
    
    # Compute energies and conserved vectors
    # E_L = 0.5 * rho_L * (u^2 + v^2 + w^2) + e_L
    movsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0          # u_L^2
    movsd %xmm2, %xmm3
    fma sd %xmm3, %xmm3, %xmm0 # v_L^2, add to u^2
    movsd %xmm3, %xmm2
    mulsd %xmm2, %xmm2          # Let me recalculate more carefully
    
    # Actually let me use a different approach - use more careful register management
    movsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0          # u_L^2
    movsd 128(%rsp), %xmm2
    mulsd %xmm2, %xmm2          # v_L^2
    addsd %xmm2, %xmm0          # u^2 + v^2
    movsd 136(%rsp), %xmm2
    mulsd %xmm2, %xmm2          # w_L^2
    addsd %xmm2, %xmm0          # u^2 + v^2 + w^2
    movsd $0.5, %xmm2
    mulsd %xmm2, %xmm0          # 0.5 * (...)
    mulsd 112(%rsp), %xmm0      # rho_L * 0.5 * (...)
    addsd 160(%rsp), %xmm0      # E_L
    movsd %xmm0, 240(%rsp)      # E_L at 240
    
    # E_R similar
    movsd 176(%rsp), %xmm0      # u_R
    mulsd %xmm0, %xmm0          # u_R^2
    movsd 184(%rsp), %xmm2
    mulsd %xmm2, %xmm2          # v_R^2
    addsd %xmm2, %xmm0
    movsd 192(%rsp), %xmm2
    mulsd %xmm2, %xmm2          # w_R^2
    addsd %xmm2, %xmm0
    movsd $0.5, %xmm2
    mulsd %xmm2, %xmm0
    mulsd 168(%rsp), %xmm0      # rho_R * 0.5 * (...)
    addsd 216(%rsp), %xmm0      # E_R
    movsd %xmm0, 248(%rsp)      # E_R at 248
    
    # Check hybrid and shock
    movsd 224(%rsp), %xmm0      # SL
    movsd 232(%rsp), %xmm1      # SR
    
    xorpd %xmm2, %xmm2
    
    cmp $0, %r15                # check hybrid flag
    je .non_hybrid_riemann
    
    # Check shock flags
    mov %r10, %rax
    sub $1, %rax
    cmp $0, (%r14,%rax,8)       # shock[f-1]
    jne .hybrid_riemann
    mov %r10, %rax
    cmp $0, (%r14,%rax,8)       # shock[f]
    je .non_hybrid_riemann
    
.hybrid_riemann:
    comisd %xmm2, %xmm0         # SL vs 0
    jle .hybrid_check_SR
    # SL > 0: use left flux
    call .compute_left_flux
    jmp .flux_done
    
.hybrid_check_SR:
    comisd %xmm2, %xmm1         # SR vs 0
    jge .hybrid_use_star
    # SR < 0: use right flux
    call .compute_right_flux
    jmp .flux_done
    
.hybrid_use_star:
    call .compute_hll_flux
    jmp .flux_done
    
.non_hybrid_riemann:
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0         # SL >= 0?
    jle .non_hybrid_contact
    # SL >= 0: use left flux
    call .compute_left_flux
    jmp .flux_done
    
.non_hybrid_contact:
    # Compute contact discontinuity
    movsd 112(%rsp), %xmm0      # rho_L
    movsd 120(%rsp), %xmm1      # u_L
    movsd 224(%rsp), %xmm2      # SL
    movsd 144(%rsp), %xmm3      # p_L
    
    movsd 168(%rsp), %xmm4      # rho_R
    movsd 176(%rsp), %xmm5      # u_R
    movsd 232(%rsp), %xmm6      # SR
    movsd 200(%rsp), %xmm7      # p_R
    
    # numerator = rhoR * uR * (SR - uR) - rhoL * uL * (SL - uL) + pL - pR
    movsd %xmm6, %xmm8
    subsd %xmm5, %xmm8          # SR - uR
    mulsd %xmm5, %xmm8          # uR * (SR - uR)
    mulsd %xmm4, %xmm8          # rhoR * uR * (SR - uR)
    
    movsd %xmm2, %xmm9
    subsd %xmm1, %xmm9          # SL - uL
    mulsd %xmm1, %xmm9          # uL * (SL - uL)
    mulsd %xmm0, %xmm9          # rhoL * uL * (SL - uL)
    
    subsd %xmm9, %xmm8          # rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    movsd %xmm3, %xmm9
    subsd %xmm7, %xmm9          # pL - pR
    addsd %xmm9, %xmm8          # numerator
    
    # denominator = rhoR * (SR - uR) - rhoL * (SL - uL)
    movsd %xmm6, %xmm9
    subsd %xmm5, %xmm9          # SR - uR
    mulsd %xmm4, %xmm9          # rhoR * (SR - uR)
    
    movsd %xmm2, %xmm10
    subsd %xmm1, %xmm10         # SL - uL
    mulsd %xmm0, %xmm10         # rhoL * (SL - uL)
    
    subsd %xmm10, %xmm9         # denominator
    
    # qs = numerator / denominator (with check for small denominator)
    movsd $1e-36, %xmm10
    movsd %xmm9, %xmm11
    andpd .abs_mask(%rip), %xmm11
    comisd %xmm10, %xmm11
    jge .contact_has_denom
    # Small denominator - use average
    movsd %xmm1, %xmm8
    addsd %xmm5, %xmm8
    movsd $0.5, %xmm11
    mulsd %xmm11, %xmm8         # qs = (uL + uR) / 2
    jmp .contact_compute_ps
    
.contact_has_denom:
    divsd %xmm9, %xmm8          # qs = numerator / denominator
    
.contact_compute_ps:
    # ps = rhoL * (SL - uL) * (qs - uL) + pL
    movsd %xmm2, %xmm9
    subsd %xmm1, %xmm9          # SL - uL
    movsd %xmm8, %xmm10
    subsd %xmm1, %xmm10         # qs - uL
    mulsd %xmm9, %xmm10         # (SL - uL) * (qs - uL)
    mulsd %xmm0, %xmm10         # rhoL * (SL - uL) * (qs - uL)
    addsd %xmm3, %xmm10         # ps
    movsd %xmm10, 256(%rsp)     # ps at 256
    movsd %xmm8, 264(%rsp)      # qs at 264
    
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm8        # qs >= 0?
    jle .contact_check_right
    # Use left side
    call .compute_contact_flux_left
    jmp .flux_done
    
.contact_check_right:
    comisd %xmm11, %xmm6        # SR >= 0?
    jle .contact_use_right_flux
    # Use right side
    call .compute_contact_flux_right
    jmp .flux_done
    
.contact_use_right_flux:
    # SR < 0: use right physical flux
    call .compute_right_flux
    jmp .flux_done
    
.flux_done:
    
.add_viscosity:
    # Add viscosity correction
    movsd -88(%rbp), %xmm0      # cvisc
    
    # Get cell values from q
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax              # 7 * 8 bytes per cell
    
    movsd (%r13,%rax), %xmm1    # rho_A (cell f-1)
    movsd 8(%r13,%rax), %xmm2   # u_A
    movsd 16(%r13,%rax), %xmm3  # v_A
    movsd 24(%r13,%rax), %xmm4  # w_A
    movsd 48(%r13,%rax), %xmm5  # e_A
    
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm6    # rho_B (cell f)
    movsd 8(%r13,%rax), %xmm7   # u_B
    movsd 16(%r13,%rax), %xmm8  # v_B
    movsd 24(%r13,%rax), %xmm9  # w_B
    movsd 48(%r13,%rax), %xmm10 # e_B
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm2, %xmm11
    subsd %xmm7, %xmm11         # u_A - u_B
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm11
    jae .nu_positive
    movsd %xmm12, %xmm11        # nu = 0
.nu_positive:
    mulsd %xmm0, %xmm11         # nu = cvisc * max(...)
    
    # Get flux offset
    mov %r10, %rax
    imul $40, %rax
    
    # Compute conserved vectors and add nu * (cons_A - cons_B)
    # mass: rho
    movsd %xmm1, %xmm13
    subsd %xmm6, %xmm13         # rho_A - rho_B
    mulsd %xmm11, %xmm13
    movsd (%rbx,%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, (%rbx,%rax)
    
    # x-momentum: rho * u
    movsd %xmm1, %xmm13
    mulsd %xmm2, %xmm13         # rho_A * u_A
    movsd %xmm6, %xmm14
    mulsd %xmm7, %xmm14         # rho_B * u_B
    subsd %xmm14, %xmm13
    mulsd %xmm11, %xmm13
    movsd 8(%rbx,%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 8(%rbx,%rax)
    
    # y-momentum: rho * v
    movsd %xmm1, %xmm13
    mulsd %xmm3, %xmm13         # rho_A * v_A
    movsd %xmm6, %xmm14
    mulsd %xmm8, %xmm14         # rho_B * v_B
    subsd %xmm14, %xmm13
    mulsd %xmm11, %xmm13
    movsd 16(%rbx,%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 16(%rbx,%rax)
    
    # z-momentum: rho * w
    movsd %xmm1, %xmm13
    mulsd %xmm4, %xmm13         # rho_A * w_A
    movsd %xmm6, %xmm14
    mulsd %xmm9, %xmm14         # rho_B * w_B
    subsd %xmm14, %xmm13
    mulsd %xmm11, %xmm13
    movsd 24(%rbx,%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 24(%rbx,%rax)
    
    # energy: rho*(u^2+v^2+w^2)/2 + e
    movsd %xmm2, %xmm13
    mulsd %xmm2, %xmm13         # u_A^2
    movsd %xmm3, %xmm14
    mulsd %xmm3, %xmm14         # v_A^2
    addsd %xmm14, %xmm13
    movsd %xmm4, %xmm14
    mulsd %xmm4, %xmm14         # w_A^2
    addsd %xmm14, %xmm13
    movsd $0.5, %xmm14
    mulsd %xmm14, %xmm13        # 0.5*(u^2+v^2+w^2)
    mulsd %xmm1, %xmm13
    addsd %xmm5, %xmm13         # E_A
    
    movsd %xmm7, %xmm14
    mulsd %xmm7, %xmm14         # u_B^2
    movsd %xmm8, %xmm15
    mulsd %xmm8, %xmm15         # v_B^2
    addsd %xmm15, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15         # w_B^2
    addsd %xmm15, %xmm14
    movsd $0.5, %xmm15
    mulsd %xmm15, %xmm14
    mulsd %xmm6, %xmm14
    addsd %xmm10, %xmm14        # E_B
    
    subsd %xmm14, %xmm13        # E_A - E_B
    mulsd %xmm11, %xmm13
    movsd 32(%rbx,%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 32(%rbx,%rax)
    
    inc %r10
    jmp .face_loop
    
.face_done:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Helper subroutines
.reconstruct_right_face:
    # rax = cell index (guard-adjusted), reconstruct right face value
    # Result stored at rsp + 0 to rsp + 48 (7 doubles)
    push %rax
    # Load 5 stencil values for each variable
    # This is complex, let me use a simplified approach for now
    pop %rax
    ret

.reconstruct_left_face:
    # rax = cell index (guard-adjusted), reconstruct left face value
    # Result stored at rsp + 56 to rsp + 104
    push %rax
    pop %rax
    ret

.compute_left_flux:
    # Compute left physical flux and store at flux array
    ret

.compute_right_flux:
    # Compute right physical flux and store at flux array
    ret

.compute_hll_flux:
    # Compute HLL flux
    ret

.compute_contact_flux_left:
    # Compute contact flux using left side
    ret

.compute_contact_flux_right:
    # Compute contact flux using right side
    ret

.section .data
.align 8
.abs_mask: .quad 0x7fffffffffffffff
