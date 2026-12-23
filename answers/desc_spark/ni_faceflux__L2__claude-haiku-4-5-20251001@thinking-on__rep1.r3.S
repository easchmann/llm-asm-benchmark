.section .data
.align 8
.eta:     .double 1e-99
.c1_36:   .double 1e-36
.g_p0:    .double 0.1
.g_p1:    .double 0.6
.g_p2:    .double 0.3
.g_m0:    .double 0.3
.g_m1:    .double 0.6
.g_m2:    .double 0.1
.half:    .double 0.5
.zero:    .double 0.0
.one:     .double 1.0
.c13_12:  .double 1.083333333333333
.c1_4:    .double 0.25
.c1_6:    .double 0.166666666666667
.c5_6:    .double 0.833333333333333
.c11_6:   .double 1.833333333333333
.c7_6:    .double 1.166666666666667
.c1_3:    .double 0.333333333333333
.c85:     .double 0.85
.c75:     .double 0.75
.c25:     .double 0.25

.text
.globl ni_faceflux

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    # Save registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments to stack
    movq %rdi, -8(%rbp)     # n
    movq %rsi, -16(%rbp)    # q
    movq %rdx, -24(%rbp)    # shock
    movb %cl, -25(%rbp)     # hybrid (FIXED: was movq to r15b)
    movq %r8, -32(%rbp)     # flux
    movsd %xmm0, -40(%rbp)  # tiny
    movsd %xmm1, -48(%rbp)  # smalldens
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm3, -64(%rbp)  # cvisc
    
    movq -8(%rbp), %r12     # r12 = n
    movq -16(%rbp), %r13    # r13 = q
    movq -24(%rbp), %r14    # r14 = shock
    movq -32(%rbp), %r15    # r15 = flux
    
    # Main loop: process each face f from 0 to n
    xorq %r10, %r10         # r10 = f
    
.loop_faces:
    cmpq %r12, %r10
    jg .end_loop
    
    # Cell A = f-1, Cell B = f
    movq %r10, %rax
    decq %rax               # rax = A = f-1
    movq %r10, %rcx         # rcx = B = f
    
    # Compute offsets: offset = (cell + 3) * 56
    movq %rax, %rbx
    addq $3, %rbx
    imulq $56, %rbx         # offset_A
    
    movq %rcx, %rdx
    addq $3, %rdx
    imulq $56, %rdx         # offset_B
    
    # Load cell A (7 doubles: rho, u, v, w, p, gamma, eps)
    movsd (%r13,%rbx), %xmm0    # rho_A
    movsd 8(%r13,%rbx), %xmm1   # u_A
    movsd 16(%r13,%rbx), %xmm2  # v_A
    movsd 24(%r13,%rbx), %xmm3  # w_A
    movsd 32(%r13,%rbx), %xmm4  # p_A
    movsd 40(%r13,%rbx), %xmm5  # gamma_A
    movsd 48(%r13,%rbx), %xmm6  # eps_A
    
    # Store cell A in temp storage (stack)
    movsd %xmm0, -72(%rbp)  # rho_A
    movsd %xmm1, -80(%rbp)  # u_A
    movsd %xmm2, -88(%rbp)  # v_A
    movsd %xmm3, -96(%rbp)  # w_A
    movsd %xmm4, -104(%rbp) # p_A
    movsd %xmm5, -112(%rbp) # gamma_A
    movsd %xmm6, -120(%rbp) # eps_A
    
    # Load cell B
    movsd (%r13,%rdx), %xmm0    # rho_B
    movsd 8(%r13,%rdx), %xmm1   # u_B
    movsd 16(%r13,%rdx), %xmm2  # v_B
    movsd 24(%r13,%rdx), %xmm3  # w_B
    movsd 32(%r13,%rdx), %xmm4  # p_B
    movsd 40(%r13,%rdx), %xmm5  # gamma_B
    movsd 48(%r13,%rdx), %xmm6  # eps_B
    
    # Store cell B in temp storage
    movsd %xmm0, -128(%rbp) # rho_B
    movsd %xmm1, -136(%rbp) # u_B
    movsd %xmm2, -144(%rbp) # v_B
    movsd %xmm3, -152(%rbp) # w_B
    movsd %xmm4, -160(%rbp) # p_B
    movsd %xmm5, -168(%rbp) # gamma_B
    movsd %xmm6, -176(%rbp) # eps_B
    
    # Apply density and pressure floors
    movsd -48(%rbp), %xmm7  # smalldens
    movsd -56(%rbp), %xmm8  # smallpres
    
    movsd -72(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -72(%rbp)
    
    movsd -128(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -128(%rbp)
    
    movsd -104(%rbp), %xmm0
    maxsd %xmm8, %xmm0
    movsd %xmm0, -104(%rbp)
    
    movsd -160(%rbp), %xmm0
    maxsd %xmm8, %xmm0
    movsd %xmm0, -160(%rbp)
    
    # Check for vacuum
    movsd -40(%rbp), %xmm9  # tiny
    xorq %r8, %r8           # vacuum flag
    
    movsd -72(%rbp), %xmm0
    ucomisd %xmm9, %xmm0
    setb %r8b
    
    movsd -128(%rbp), %xmm0
    ucomisd %xmm9, %xmm0
    setb %al
    orb %al, %r8b
    
    movsd -104(%rbp), %xmm0
    ucomisd %xmm9, %xmm0
    setb %al
    orb %al, %r8b
    
    movsd -160(%rbp), %xmm0
    ucomisd %xmm9, %xmm0
    setb %al
    orb %al, %r8b
    
    testb %r8b, %r8b
    jnz .vacuum_case
    
    # Compute Riemann flux: simple approach
    # Sound speeds: c = sqrt(gamma * p / rho)
    movsd -112(%rbp), %xmm0 # gamma_A
    movsd -104(%rbp), %xmm1 # p_A
    movsd -72(%rbp), %xmm2  # rho_A
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    divsd %xmm2, %xmm7
    sqrtsd %xmm7, %xmm7     # c_A
    
    movsd -168(%rbp), %xmm3 # gamma_B
    movsd -160(%rbp), %xmm4 # p_B
    movsd -128(%rbp), %xmm5 # rho_B
    movsd %xmm3, %xmm8
    mulsd %xmm4, %xmm8
    divsd %xmm5, %xmm8
    sqrtsd %xmm8, %xmm8     # c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd -80(%rbp), %xmm0  # u_A
    movsd %xmm0, %xmm1
    subsd %xmm7, %xmm1      # u_A - c_A
    
    movsd -136(%rbp), %xmm2 # u_B
    movsd %xmm2, %xmm3
    subsd %xmm8, %xmm3      # u_B - c_B
    
    movsd %xmm1, %xmm6
    cmpsd %xmm3, %xmm6
    minsd %xmm3, %xmm1      # S_L
    movsd %xmm1, -184(%rbp) # Save S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd -80(%rbp), %xmm0  # u_A
    movsd %xmm0, %xmm1
    addsd %xmm7, %xmm1      # u_A + c_A
    
    movsd -136(%rbp), %xmm2 # u_B
    movsd %xmm2, %xmm3
    addsd %xmm8, %xmm3      # u_B + c_B
    
    maxsd %xmm3, %xmm1      # S_R
    movsd %xmm1, -192(%rbp) # Save S_R
    
    # Choose flux based on wave speeds
    movsd -184(%rbp), %xmm0 # S_L
    movsd .zero(%rip), %xmm1
    
    cmpsd %xmm1, %xmm0
    ja .use_left_flux
    
    movsd -192(%rbp), %xmm0 # S_R
    cmpsd %xmm0, %xmm1
    jbe .use_right_flux
    
    # Transonic: use left flux for now
    jmp .use_left_flux
    
.use_left_flux:
    # Flux = (rho_A u_A, rho_A u_A^2 + p_A, rho_A u_A v_A, rho_A u_A w_A, (E_A + p_A) u_A)
    # where E_A = rho_A |u_A|^2 / 2 + eps_A
    
    movq %r10, %rsi
    imulq $40, %rsi         # 5 components * 8 bytes
    
    movsd -72(%rbp), %xmm0  # rho_A
    movsd -80(%rbp), %xmm1  # u_A
    
    # F_mass = rho_A * u_A
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r15,%rsi)
    
    # F_momx = rho_A * u_A^2 + p_A
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2      # u_A^2
    mulsd %xmm0, %xmm2      # rho_A * u_A^2
    movsd -104(%rbp), %xmm3 # p_A
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%r15,%rsi)
    
    # F_momy = rho_A * u_A * v_A
    movsd %xmm0, %xmm2
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm2
    movsd -88(%rbp), %xmm1  # v_A
    mulsd %xmm1, %xmm2
    movsd %xmm2, 16(%r15,%rsi)
    
    # F_momz = rho_A * u_A * w_A
    movsd %xmm0, %xmm2
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm2
    movsd -96(%rbp), %xmm1  # w_A
    mulsd %xmm1, %xmm2
    movsd %xmm2, 24(%r15,%rsi)
    
    # F_energy = (E_A + p_A) * u_A
    movsd -72(%rbp), %xmm0  # rho_A
    movsd -80(%rbp), %xmm1  # u_A
    movsd -88(%rbp), %xmm2  # v_A
    movsd -96(%rbp), %xmm3  # w_A
    
    # Compute |u_A|^2
    movsd %xmm1, %xmm4
    mulsd %xmm4, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4      # |u_A|^2
    
    movsd .half(%rip), %xmm5
    mulsd %xmm4, %xmm5      # |u_A|^2 / 2
    mulsd %xmm0, %xmm5      # rho_A * |u_A|^2 / 2
    movsd -120(%rbp), %xmm6 # eps_A
    addsd %xmm6, %xmm5      # E_A
    movsd -104(%rbp), %xmm6 # p_A
    addsd %xmm6, %xmm5      # E_A + p_A
    movsd -80(%rbp), %xmm1  # u_A
    mulsd %xmm1, %xmm5
    movsd %xmm5, 32(%r15,%rsi)
    
    jmp .apply_viscosity
    
.use_right_flux:
    # Flux from right state B
    movq %r10, %rsi
    imulq $40, %rsi
    
    movsd -128(%rbp), %xmm0 # rho_B
    movsd -136(%rbp), %xmm1 # u_B
    
    # F_mass = rho_B * u_B
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r15,%rsi)
    
    # F_momx = rho_B * u_B^2 + p_B
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    mulsd %xmm0, %xmm2
    movsd -160(%rbp), %xmm3 # p_B
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%r15,%rsi)
    
    # F_momy = rho_B * u_B * v_B
    movsd %xmm0, %xmm2
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm2
    movsd -144(%rbp), %xmm1 # v_B
    mulsd %xmm1, %xmm2
    movsd %xmm2, 16(%r15,%rsi)
    
    # F_momz = rho_B * u_B * w_B
    movsd %xmm0, %xmm2
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm2
    movsd -152(%rbp), %xmm1 # w_B
    mulsd %xmm1, %xmm2
    movsd %xmm2, 24(%r15,%rsi)
    
    # F_energy
    movsd -128(%rbp), %xmm0 # rho_B
    movsd -136(%rbp), %xmm1 # u_B
    movsd -144(%rbp), %xmm2 # v_B
    movsd -152(%rbp), %xmm3 # w_B
    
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
    movsd -176(%rbp), %xmm6 # eps_B
    addsd %xmm6, %xmm5
    movsd -160(%rbp), %xmm6 # p_B
    addsd %xmm6, %xmm5
    movsd -136(%rbp), %xmm1 # u_B
    mulsd %xmm1, %xmm5
    movsd %xmm5, 32(%r15,%rsi)
    
    jmp .apply_viscosity
    
.vacuum_case:
    # All fluxes are zero
    movq %r10, %rsi
    imulq $40, %rsi
    movsd .zero(%rip), %xmm0
    movsd %xmm0, (%r15,%rsi)
    movsd %xmm0, 8(%r15,%rsi)
    movsd %xmm0, 16(%r15,%rsi)
    movsd %xmm0, 24(%r15,%rsi)
    movsd %xmm0, 32(%r15,%rsi)
    
    jmp .next_face
    
.apply_viscosity:
    # Artificial viscosity: nu = cvisc * max(u_A - u_B, 0)
    movsd -64(%rbp), %xmm0  # cvisc
    movsd .zero(%rip), %xmm1
    
    ucomisd %xmm1, %xmm0
    je .next_face
    
    movsd -80(%rbp), %xmm2  # u_A
    movsd -136(%rbp), %xmm3 # u_B
    subsd %xmm3, %xmm2
    maxsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2      # nu
    
    movq %r10, %rsi
    imulq $40, %rsi
    
    # Add nu * (rho_A - rho_B) to mass flux
    movsd -72(%rbp), %xmm0  # rho_A
    movsd -128(%rbp), %xmm3 # rho_B
    subsd %xmm3, %xmm0
    mulsd %xmm2, %xmm0
    addsd (%r15,%rsi), %xmm0
    movsd %xmm0, (%r15,%rsi)
    
    # Add nu * (u_A*rho_A - u_B*rho_B) to x-momentum
    movsd -72(%rbp), %xmm0  # rho_A
    movsd -80(%rbp), %xmm1  # u_A
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm3 # rho_B
    movsd -136(%rbp), %xmm4 # u_B
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm0
    mulsd %xmm2, %xmm0
    addsd 8(%r15,%rsi), %xmm0
    movsd %xmm0, 8(%r15,%rsi)
    
    # Add nu * (rho_A*v_A - rho_B*v_B) to y-momentum
    movsd -72(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm3
    movsd -144(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm0
    mulsd %xmm2, %xmm0
    addsd 16(%r15,%rsi), %xmm0
    movsd %xmm0, 16(%r15,%rsi)
    
    # Add nu * (rho_A*w_A - rho_B*w_B) to z-momentum
    movsd -72(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm3
    movsd -152(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm0
    mulsd %xmm2, %xmm0
    addsd 24(%r15,%rsi), %xmm0
    movsd %xmm0, 24(%r15,%rsi)
    
    # Add nu * (E_A - E_B) to energy
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm3
    movsd -96(%rbp), %xmm4
    
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    
    movsd .half(%rip), %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm0, %xmm6
    movsd -120(%rbp), %xmm7
    addsd %xmm7, %xmm6     # E_A
    
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    movsd -144(%rbp), %xmm3
    movsd -152(%rbp), %xmm4
    
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm5
    
    movsd .half(%rip), %xmm7
    mulsd %xmm5, %xmm7
    mulsd %xmm0, %xmm7
    movsd -176(%rbp), %xmm0
    addsd %xmm0, %xmm7     # E_B
    
    subsd %xmm7, %xmm6
    mulsd %xmm2, %xmm6
    addsd 32(%r15,%rsi), %xmm6
    movsd %xmm6, 32(%r15,%rsi)
    
.next_face:
    incq %r10
    jmp .loop_faces
    
.end_loop:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    movq %rbp, %rsp
    popq %rbp
    ret
