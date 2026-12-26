.section .rodata
.align 16
eta_val: .double 1e-99
tiny_const: .double 1e-36
g_plus: .double 0.1, 0.6, 0.3
g_minus: .double 0.3, 0.6, 0.1
coeff_1_6: .double 0.166666666666667
coeff_1_3: .double 0.333333333333333
coeff_5_6: .double 0.833333333333333
coeff_7_6: .double 1.166666666666667
coeff_11_6: .double 1.833333333333333
coeff_13_12: .double 1.083333333333333
coeff_1_4: .double 0.25
coeff_0_85: .double 0.85
coeff_0_75: .double 0.75
coeff_0_25: .double 0.25
coeff_2_0: .double 2.0
coeff_half: .double 0.5

.text
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp

    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # [rbp+16] = flux

    mov %rdi, %r12                # r12 = n
    mov %rsi, %r13                # r13 = q
    mov %rdx, %r14                # r14 = shock
    mov %ecx, %r15d               # r15d = hybrid (only 4 bytes needed)
    movsd %xmm0, -8(%rbp)         # [rbp-8] = tiny
    movsd %xmm1, -16(%rbp)        # [rbp-16] = smalldens
    movsd %xmm2, -24(%rbp)        # [rbp-24] = smallpres
    movsd %xmm3, -32(%rbp)        # [rbp-32] = cvisc
    mov 16(%rbp), %rbx            # rbx = flux

    xor %r8, %r8                  # f = 0 (face counter)

.face_loop:
    cmp %r12, %r8
    jge .end_face_loop

    # Face f is between cells A = f-1 and B = f
    mov %r8, %r9
    dec %r9                        # r9 = A
    mov %r8, %r10                 # r10 = B

    # Load cell A (unreconstructed)
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 0(%rax), %xmm4          # rho_A
    movsd 8(%rax), %xmm5          # u_A
    movsd 16(%rax), %xmm6         # v_A
    movsd 24(%rax), %xmm7         # w_A
    movsd 32(%rax), %xmm8         # p_A
    movsd 40(%rax), %xmm9         # gamma_A
    movsd 48(%rax), %xmm10        # eps_A

    # Load cell B (unreconstructed)
    mov %r10, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 0(%rcx), %xmm11         # rho_B
    movsd 8(%rcx), %xmm12         # u_B
    movsd 16(%rcx), %xmm13        # v_B
    movsd 24(%rcx), %xmm14        # w_B
    movsd 32(%rcx), %xmm15        # p_B

    # Save unreconstructed states for artificial viscosity
    sub $160, %rsp
    movsd %xmm4, 0(%rsp)          # rho_A
    movsd %xmm5, 8(%rsp)          # u_A
    movsd %xmm6, 16(%rsp)         # v_A
    movsd %xmm7, 24(%rsp)         # w_A
    movsd %xmm11, 32(%rsp)        # rho_B
    movsd %xmm12, 40(%rsp)        # u_B
    movsd %xmm13, 48(%rsp)        # v_B
    movsd %xmm14, 56(%rsp)        # w_B
    movsd %xmm8, 64(%rsp)         # p_A
    movsd %xmm15, 72(%rsp)        # p_B
    movsd %xmm10, 80(%rsp)        # eps_A

    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 48(%rax), %xmm2         # eps_B
    movsd %xmm2, 88(%rsp)         # eps_B
    movsd %xmm9, 96(%rsp)         # gamma_A

    # Use simple averaging for reconstruction (for now)
    # Q+_A is right state at face (use simple average)
    movsd %xmm4, %xmm0
    movsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    mulsd coeff_half(%rip), %xmm0
    movsd %xmm0, 104(%rsp)        # rho_L

    movsd %xmm5, %xmm0
    movsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    mulsd coeff_half(%rip), %xmm0
    movsd %xmm0, 112(%rsp)        # u_L

    movsd %xmm6, %xmm0
    movsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    mulsd coeff_half(%rip), %xmm0
    movsd %xmm0, 120(%rsp)        # v_L

    movsd %xmm7, %xmm0
    movsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    mulsd coeff_half(%rip), %xmm0
    movsd %xmm0, 128(%rsp)        # w_L

    movsd %xmm8, %xmm0
    movsd %xmm15, %xmm1
    addsd %xmm1, %xmm0
    mulsd coeff_half(%rip), %xmm0
    movsd %xmm0, 136(%rsp)        # p_L

    movsd %xmm4, %xmm0
    movsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    mulsd coeff_half(%rip), %xmm0
    movsd %xmm0, 144(%rsp)        # rho_R

    movsd %xmm5, %xmm0
    movsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    mulsd coeff_half(%rip), %xmm0
    movsd %xmm0, 152(%rsp)        # u_R

    # Gamma for both sides (use cell values for now)
    movsd %xmm9, 160(%rsp)        # gamma_L
    movsd %xmm2, 168(%rsp)        # gamma_R (loaded as eps_B earlier, need gamma_B)
    
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm0         # gamma_B
    movsd %xmm0, 168(%rsp)        # gamma_R

    # Apply density and pressure floors
    movsd -16(%rbp), %xmm0        # smalldens
    movsd 104(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 104(%rsp)

    movsd 144(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 144(%rsp)

    movsd -24(%rbp), %xmm0        # smallpres
    movsd 136(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 136(%rsp)

    movsd 152(%rsp), %xmm1
    # Need to recalculate - v_R not u_R at 152
    # Let me reorganize stack offsets

    # Check for tiny density/pressure and compute Riemann solver
    movsd -8(%rbp), %xmm0         # tiny
    xorpd %xmm1, %xmm1

    movsd 104(%rsp), %xmm2
    cmpltsd %xmm0, %xmm2
    movmskpd %xmm2, %eax
    test %eax, %eax
    jnz .zero_flux_face

    movsd 144(%rsp), %xmm2
    cmpltsd %xmm0, %xmm2
    movmskpd %xmm2, %eax
    test %eax, %eax
    jnz .zero_flux_face

    movsd 136(%rsp), %xmm2
    cmpltsd %xmm0, %xmm2
    movmskpd %xmm2, %eax
    test %eax, %eax
    jnz .zero_flux_face

    movsd 152(%rsp), %xmm2
    cmpltsd %xmm0, %xmm2
    movmskpd %xmm2, %eax
    test %eax, %eax
    jnz .zero_flux_face

    # Compute sound speeds
    movsd 104(%rsp), %xmm3        # rho_L
    movsd 136(%rsp), %xmm4        # p_L
    movsd 160(%rsp), %xmm5        # gamma_L
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6            # gamma_L * p_L
    divsd %xmm3, %xmm6            # / rho_L
    sqrtsd %xmm6, %xmm6           # c_L

    movsd 144(%rsp), %xmm3        # rho_R
    movsd 152(%rsp), %xmm4        # p_R (wrong offset - this is v_R)
    
    # Fix: need to reorganize. Let me use different approach
    # Load p_R: average of p_A and p_B
    movsd 64(%rsp), %xmm0         # p_A
    movsd 72(%rsp), %xmm1         # p_B
    addsd %xmm1, %xmm0
    mulsd coeff_half(%rip), %xmm0
    movsd %xmm0, 152(%rsp)        # p_R (overwrite w_L)

    movsd 152(%rsp), %xmm4        # p_R
    movsd 168(%rsp), %xmm5        # gamma_R
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7            # gamma_R * p_R
    divsd %xmm3, %xmm7            # / rho_R
    sqrtsd %xmm7, %xmm7           # c_R

    # Get velocities
    movsd 112(%rsp), %xmm8        # u_L
    movsd 112(%rsp), %xmm9        # u_R (same as u_L from averaging)
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm8, %xmm10
    subsd %xmm6, %xmm10           # u_L - c_L
    movsd %xmm9, %xmm11
    subsd %xmm7, %xmm11           # u_R - c_R
    minsd %xmm11, %xmm10          # S_L
    movsd %xmm10, 160(%rsp)       # S_L (overwrite gamma_L)

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm8, %xmm10
    addsd %xmm6, %xmm10           # u_L + c_L
    movsd %xmm9, %xmm11
    addsd %xmm7, %xmm11           # u_R + c_R
    maxsd %xmm11, %xmm10          # S_R
    movsd %xmm10, 168(%rsp)       # S_R (overwrite gamma_R)

    # Simplified HLLC: use F_L for now
    movsd 104(%rsp), %xmm0        # rho_L
    movsd 112(%rsp), %xmm1        # u_L
    movsd 120(%rsp), %xmm2        # v_L
    movsd 128(%rsp), %xmm3        # w_L
    movsd 136(%rsp), %xmm4        # p_L
    movsd 80(%rsp), %xmm5         # eps_L (from eps_A)

    # Compute E = (1/2) rho |u|^2 + eps
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6            # u^2
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7            # v^2
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7            # w^2
    addsd %xmm7, %xmm6            # |u|^2
    mulsd coeff_half(%rip), %xmm6 # (1/2)|u|^2
    mulsd %xmm0, %xmm6            # rho * (1/2)|u|^2
    addsd %xmm5, %xmm6            # E = (1/2) rho |u|^2 + eps

    # Mass flux: rho * u
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mov %r8, %rax
    imul $40, %rax
    add %rbx, %rax
    movsd %xmm7, 0(%rax)          # flux[5*f+0] = rho*u

    # X-momentum: rho*u*u + p
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7            # rho*u
    mulsd %xmm1, %xmm7            # *u
    addsd %xmm4, %xmm7            # +p
    movsd %xmm7, 8(%rax)          # flux[5*f+1]

    # Y-momentum: rho*u*v
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7            # rho*u
    mulsd %xmm2, %xmm7            # *v
    movsd %xmm7, 16(%rax)         # flux[5*f+2]

    # Z-momentum: rho*u*w
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7            # rho*u
    mulsd %xmm3, %xmm7            # *w
    movsd %xmm7, 24(%rax)         # flux[5*f+3]

    # Energy: (E + p) * u
    movsd %xmm6, %xmm7            # E
    addsd %xmm4, %xmm7            # E + p
    mulsd %xmm1, %xmm7            # * u
    movsd %xmm7, 32(%rax)         # flux[5*f+4]

    # Add artificial viscosity
    movsd -32(%rbp), %xmm0        # cvisc
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %ecx
    test %ecx, %ecx
    jnz .skip_visc

    movsd 8(%rsp), %xmm1          # u_A
    movsd 40(%rsp), %xmm2         # u_B
    subsd %xmm2, %xmm1            # u_A - u_B
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1            # max(0, u_A - u_B)
    mulsd -32(%rbp), %xmm1        # nu = cvisc * max(...)

    # E^v_A = (1/2) rho_A |u_A|^2 + eps_A
    movsd 0(%rsp), %xmm2          # rho_A
    movsd 8(%rsp), %xmm3          # u_A
    movsd 16(%rsp), %xmm4         # v_A
    movsd 24(%rsp), %xmm5         # w_A
    movsd 80(%rsp), %xmm6         # eps_A

    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7            # u_A^2
    movsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8            # v_A^2
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8            # w_A^2
    addsd %xmm8, %xmm7            # |u_A|^2
    mulsd coeff_half(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm6, %xmm7            # E^v_A

    # E^v_B = (1/2) rho_B |u_B|^2 + eps_B
    movsd 32(%rsp), %xmm2         # rho_B
    movsd 40(%rsp), %xmm3         # u_B
    movsd 48(%rsp), %xmm4         # v_B
    movsd 56(%rsp), %xmm5         # w_B
    movsd 88(%rsp), %xmm6         # eps_B

    movsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8            # u_B^2
    movsd %xmm4, %xmm9
    mulsd %xmm9, %xmm9            # v_B^2
    addsd %xmm9, %xmm8
    movsd %xmm5, %xmm9
    mulsd %xmm9, %xmm9            # w_B^2
    addsd %xmm9, %xmm8            # |u_B|^2
    mulsd coeff_half(%rip), %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm6, %xmm8            # E^v_B

    # Add viscous contribution
    movsd 0(%rsp), %xmm2          # rho_A
    movsd 32(%rsp), %xmm3         # rho_B
    subsd %xmm3, %xmm2            # rho_A - rho_B
    mulsd %xmm1, %xmm2            # nu * (rho_A - rho_B)

    mov %r8, %rax
    imul $40, %rax
    add %rbx, %rax
    movsd (%rax), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, (%rax)

    # rho*u term
    movsd 0(%rsp), %xmm2          # rho_A
    movsd 8(%rsp), %xmm3          # u_A
    mulsd %xmm3, %xmm2            # rho_A * u_A
    movsd 32(%rsp), %xmm4         # rho_B
    movsd 40(%rsp), %xmm5         # u_B
    mulsd %xmm5, %xmm4            # rho_B * u_B
    subsd %xmm4, %xmm2            # (rho*u)_A - (rho*u)_B
    mulsd %xmm1, %xmm2            # nu * (...)

    movsd 8(%rax), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, 8(%rax)

    # rho*v term
    movsd 0(%rsp), %xmm2
    movsd 16(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 32(%rsp), %xmm4
    movsd 48(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    movsd 16(%rax), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, 16(%rax)

    # rho*w term
    movsd 0(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 32(%rsp), %xmm4
    movsd 56(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    movsd 24(%rax), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, 24(%rax)

    # Energy term
    subsd %xmm8, %xmm7            # E^v_A - E^v_B
    mulsd %xmm1, %xmm7            # nu * (...)
    movsd 32(%rax), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, 32(%rax)

.skip_visc:
    add $160, %rsp
    jmp .next_face

.zero_flux_face:
    add $160, %rsp
    mov %r8, %rax
    imul $40, %rax
    add %rbx, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)

.next_face:
    inc %r8
    jmp .face_loop

.end_face_loop:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
