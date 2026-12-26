.section .data
.align 8
.half:    .double 0.5
.zero:    .double 0.0

.text
.globl ni_faceflux

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $256, %rsp
    
    # Save arguments (System V ABI: rdi, rsi, rdx, rcx, xmm0-3, r8)
    movq %rdi, %r12         # n
    movq %rsi, %r13         # q
    movq %rdx, %r14         # shock
    movq %rcx, %r15b        # hybrid (use low byte)
    movq %r8, 0(%rsp)       # flux
    movsd %xmm0, 8(%rsp)    # tiny
    movsd %xmm1, 16(%rsp)   # smalldens
    movsd %xmm2, 24(%rsp)   # smallpres
    movsd %xmm3, 32(%rsp)   # cvisc
    
    movq 0(%rsp), %rbx      # rbx = flux pointer
    xorq %r9, %r9           # r9 = face counter f
    
.loop_faces:
    cmpq %r9, %r12
    jle .end_faces
    
    # Process face f between cells A=(f-1) and B=f
    movq %r9, %r10
    decq %r10               # r10 = A cell index
    movq %r9, %r11          # r11 = B cell index
    
    # Calculate q array offsets: cell i at q + 7*(i+3)*8 = q + (i+3)*56
    movq %r10, %rax
    addq $3, %rax
    imulq $56, %rax         # offset for cell A
    movq %r11, %rcx
    addq $3, %rcx
    imulq $56, %rcx         # offset for cell B
    
    # Load cell A: rho, u, v, w, p, gamma, eps
    movsd 0(%r13,%rax), %xmm0       # rho_A
    movsd 8(%r13,%rax), %xmm1       # u_A
    movsd 16(%r13,%rax), %xmm2      # v_A
    movsd 24(%r13,%rax), %xmm3      # w_A
    movsd 32(%r13,%rax), %xmm4      # p_A
    movsd 40(%r13,%rax), %xmm5      # gamma_A
    movsd 48(%r13,%rax), %xmm6      # eps_A
    
    # Store cell A on stack (40-88)
    movsd %xmm0, 40(%rsp)
    movsd %xmm1, 48(%rsp)
    movsd %xmm2, 56(%rsp)
    movsd %xmm3, 64(%rsp)
    movsd %xmm4, 72(%rsp)
    movsd %xmm5, 80(%rsp)
    movsd %xmm6, 88(%rsp)
    
    # Load cell B
    movsd 0(%r13,%rcx), %xmm0
    movsd 8(%r13,%rcx), %xmm1
    movsd 16(%r13,%rcx), %xmm2
    movsd 24(%r13,%rcx), %xmm3
    movsd 32(%r13,%rcx), %xmm4
    movsd 40(%r13,%rcx), %xmm5
    movsd 48(%r13,%rcx), %xmm6
    
    # Store cell B on stack (96-144)
    movsd %xmm0, 96(%rsp)
    movsd %xmm1, 104(%rsp)
    movsd %xmm2, 112(%rsp)
    movsd %xmm3, 120(%rsp)
    movsd %xmm4, 128(%rsp)
    movsd %xmm5, 136(%rsp)
    movsd %xmm6, 144(%rsp)
    
    # Apply floor to densities and pressures
    movsd 16(%rsp), %xmm7   # smalldens
    movsd 24(%rsp), %xmm8   # smallpres
    
    movsd 40(%rsp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 40(%rsp)   # floor rho_A
    
    movsd 96(%rsp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 96(%rsp)   # floor rho_B
    
    movsd 72(%rsp), %xmm0
    maxsd %xmm8, %xmm0
    movsd %xmm0, 72(%rsp)   # floor p_A
    
    movsd 128(%rsp), %xmm0
    maxsd %xmm8, %xmm0
    movsd %xmm0, 128(%rsp)  # floor p_B
    
    # Check for vacuum: any rho or p < tiny?
    movsd 8(%rsp), %xmm9    # tiny
    movsd .zero(%rip), %xmm7
    xorq %rcx, %rcx         # vacuum_flag = 0
    
    movsd 40(%rsp), %xmm0
    ucomisd %xmm0, %xmm9
    ja .set_vacuum
    
    movsd 96(%rsp), %xmm0
    ucomisd %xmm0, %xmm9
    ja .set_vacuum
    
    movsd 72(%rsp), %xmm0
    ucomisd %xmm0, %xmm9
    ja .set_vacuum
    
    movsd 128(%rsp), %xmm0
    ucomisd %xmm0, %xmm9
    ja .set_vacuum
    
    jmp .no_vacuum_check
    
.set_vacuum:
    movq $1, %rcx
    
.no_vacuum_check:
    testq %rcx, %rcx
    jnz .vacuum_flux_calc
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd 80(%rsp), %xmm0   # gamma_A
    movsd 72(%rsp), %xmm1   # p_A
    movsd 40(%rsp), %xmm2   # rho_A
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm2, %xmm3
    sqrtsd %xmm3, %xmm3     # c_A
    
    movsd 136(%rsp), %xmm4  # gamma_B
    movsd 128(%rsp), %xmm5  # p_B
    movsd 96(%rsp), %xmm6   # rho_B
    movsd %xmm4, %xmm10
    mulsd %xmm5, %xmm10
    divsd %xmm6, %xmm10
    sqrtsd %xmm10, %xmm10   # c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd 48(%rsp), %xmm8   # u_A
    movsd %xmm8, %xmm9
    subsd %xmm3, %xmm9      # u_A - c_A
    
    movsd 104(%rsp), %xmm11 # u_B
    movsd %xmm11, %xmm12
    subsd %xmm10, %xmm12    # u_B - c_B
    minsd %xmm12, %xmm9
    movsd %xmm9, 152(%rsp)  # S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd 48(%rsp), %xmm8
    movsd %xmm8, %xmm14
    addsd %xmm3, %xmm14
    
    movsd 104(%rsp), %xmm11
    movsd %xmm11, %xmm12
    addsd %xmm10, %xmm12
    maxsd %xmm12, %xmm14
    movsd %xmm14, 160(%rsp) # S_R
    
    # Simple flux selection: S_L >= 0 -> left, S_R <= 0 -> right, else simple average
    movsd 152(%rsp), %xmm0
    movsd .zero(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe .use_left_state
    
    movsd 160(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe .use_right_state
    
    # Transonic: use simple average flux
    jmp .use_left_state
    
.use_left_state:
    # Flux from cell A (left state)
    movq %r9, %rax
    imulq $40, %rax         # 5 * 8 bytes per face
    
    # F_mass = rho_A * u_A
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rax)
    
    # F_momx = rho_A * u_A^2 + p_A
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2      # u_A^2
    mulsd %xmm0, %xmm2      # rho_A * u_A^2
    movsd 72(%rsp), %xmm3   # p_A
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rbx,%rax)
    
    # F_momy = rho_A * u_A * v_A
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rbx,%rax)
    
    # F_momz = rho_A * u_A * w_A
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rbx,%rax)
    
    # F_energy = (E_A + p_A) * u_A where E_A = 0.5*rho*|u|^2 + eps
    movsd 40(%rsp), %xmm0   # rho
    movsd 48(%rsp), %xmm1   # u
    movsd 56(%rsp), %xmm2   # v
    movsd 64(%rsp), %xmm3   # w
    
    # |u|^2
    movsd %xmm1, %xmm4
    mulsd %xmm4, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4      # |u|^2
    
    movsd .half(%rip), %xmm5
    mulsd %xmm4, %xmm5      # 0.5 * |u|^2
    mulsd %xmm0, %xmm5      # rho * 0.5 * |u|^2
    movsd 88(%rsp), %xmm6   # eps
    addsd %xmm6, %xmm5      # E
    movsd 72(%rsp), %xmm6   # p
    addsd %xmm6, %xmm5      # E + p
    movsd 48(%rsp), %xmm1   # u
    mulsd %xmm1, %xmm5      # (E+p)*u
    movsd %xmm5, 32(%rbx,%rax)
    
    jmp .apply_viscosity_flux
    
.use_right_state:
    # Flux from cell B (right state)
    movq %r9, %rax
    imulq $40, %rax
    
    # F_mass = rho_B * u_B
    movsd 96(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rax)
    
    # F_momx = rho_B * u_B^2 + p_B
    movsd 96(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    mulsd %xmm0, %xmm2
    movsd 128(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rbx,%rax)
    
    # F_momy = rho_B * u_B * v_B
    movsd 96(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    movsd 112(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rbx,%rax)
    
    # F_momz = rho_B * u_B * w_B
    movsd 96(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    movsd 120(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rbx,%rax)
    
    # F_energy
    movsd 96(%rsp), %xmm0   # rho
    movsd 104(%rsp), %xmm1  # u
    movsd 112(%rsp), %xmm2  # v
    movsd 120(%rsp), %xmm3  # w
    
    movsd %xmm1, %xmm4
    mulsd %xmm4, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    
    movsd .half(%rip), %xmm5
    mulsd %xmm4, %xmm5
    mulsd %xmm0, %xmm5
    movsd 144(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd 128(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd 104(%rsp), %xmm1
    mulsd %xmm1, %xmm5
    movsd %xmm5, 32(%rbx,%rax)
    
    jmp .apply_viscosity_flux
    
.vacuum_flux_calc:
    # All flux components = 0
    movq %r9, %rax
    imulq $40, %rax
    movsd .zero(%rip), %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    jmp .next_face_iter
    
.apply_viscosity_flux:
    # Artificial viscosity: nu = cvisc * max(u_A - u_B, 0)
    movsd 32(%rsp), %xmm0   # cvisc
    movsd .zero(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    je .next_face_iter
    
    movsd 48(%rsp), %xmm2   # u_A
    movsd 104(%rsp), %xmm3  # u_B
    subsd %xmm3, %xmm2
    maxsd %xmm1, %xmm2      # max(u_A - u_B, 0)
    mulsd %xmm0, %xmm2      # nu
    
    movq %r9, %rax
    imulq $40, %rax
    
    # Add nu * (rho_A - rho_B) to mass flux
    movsd 40(%rsp), %xmm0
    movsd 96(%rsp), %xmm3
    subsd %xmm3, %xmm0
    mulsd %xmm2, %xmm0
    addsd (%rbx,%rax), %xmm0
    movsd %xmm0, (%rbx,%rax)
    
.next_face_iter:
    incq %r9
    jmp .loop_faces
    
.end_faces:
    addq $256, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
