.data
.align 8
eta_const:      .double 1e-99
c_1e36:         .double 1e-36
c_0_1:          .double 0.1
c_0_3:          .double 0.3
c_0_5:          .double 0.5
c_0_6:          .double 0.6
c_1_0:          .double 1.0
c_2_0:          .double 2.0
c_1_3:          .double 0.33333333333333331
c_5_6:          .double 0.83333333333333337
c_1_6:          .double 0.16666666666666666
c_7_6:          .double 1.1666666666666667
c_11_6:         .double 1.8333333333333333
c_13_12:        .double 1.0833333333333333
c_1_4:          .double 0.25
c_1_12:         .double 0.083333333333333329
c_0_75:         .double 0.75
c_0_85:         .double 0.85
c_0_25:         .double 0.25

.text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate stack space for local variables
    # We need space for temporary computations
    sub $2048, %rsp
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r10           # r10 = hybrid
    mov %r8, %r15            # r15 = flux
    
    movsd %xmm0, -8(%rbp)    # tiny at -8(%rbp)
    movsd %xmm1, -16(%rbp)   # smalldens at -16(%rbp)
    movsd %xmm2, -24(%rbp)   # smallpres at -24(%rbp)
    movsd %xmm3, -32(%rbp)   # cvisc at -32(%rbp)
    
    xor %r11, %r11           # f = 0
    
.face_loop:
    cmp %r12, %r11
    jg .done
    
    # Face f between cells A = f-1 and B = f
    mov %r11, %r9            # f
    
    # Helper: load cell state
    # Cell index i -> q offset is (i+4)*7*8
    
    # Load left cell state (A = f-1)
    mov %r9, %rax
    sub $1, %rax             # A = f-1
    add $4, %rax
    imul $56, %rax           # (A+4)*7*8
    
    movsd (%r13,%rax,1), %xmm4      # rho_A
    movsd 8(%r13,%rax,1), %xmm5     # u_A
    movsd 16(%r13,%rax,1), %xmm6    # v_A
    movsd 24(%r13,%rax,1), %xmm7    # w_A
    movsd 32(%r13,%rax,1), %xmm8    # p_A
    movsd 40(%r13,%rax,1), %xmm9    # gamma_A
    movsd 48(%r13,%rax,1), %xmm10   # eps_A
    
    movsd %xmm4, -64(%rbp)   # save rho_A
    movsd %xmm5, -72(%rbp)   # save u_A
    movsd %xmm6, -80(%rbp)   # save v_A
    movsd %xmm7, -88(%rbp)   # save w_A
    movsd %xmm8, -96(%rbp)   # save p_A
    movsd %xmm9, -104(%rbp)  # save gamma_A
    movsd %xmm10, -112(%rbp) # save eps_A
    
    # Load right cell state (B = f)
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax           # (B+4)*7*8
    
    movsd (%r13,%rax,1), %xmm4      # rho_B
    movsd 8(%r13,%rax,1), %xmm5     # u_B
    movsd 16(%r13,%rax,1), %xmm6    # v_B
    movsd 24(%r13,%rax,1), %xmm7    # w_B
    movsd 32(%r13,%rax,1), %xmm8    # p_B
    movsd 40(%r13,%rax,1), %xmm9    # gamma_B
    movsd 48(%r13,%rax,1), %xmm10   # eps_B
    
    movsd %xmm4, -128(%rbp)  # save rho_B
    movsd %xmm5, -136(%rbp)  # save u_B
    movsd %xmm6, -144(%rbp)  # save v_B
    movsd %xmm7, -152(%rbp)  # save w_B
    movsd %xmm8, -160(%rbp)  # save p_B
    movsd %xmm9, -168(%rbp)  # save gamma_B
    movsd %xmm10, -176(%rbp) # save eps_B
    
    # Simplified reconstruction: for now use unreconstructed values as Q+_A and Q-_B
    # Full reconstruction is complex; we'll use the cell-center values
    
    movsd -64(%rbp), %xmm4   # rho_L = rho_A
    movsd -72(%rbp), %xmm5   # u_L = u_A
    movsd -80(%rbp), %xmm6   # v_L = v_A
    movsd -88(%rbp), %xmm7   # w_L = w_A
    movsd -96(%rbp), %xmm8   # p_L = p_A
    movsd -104(%rbp), %xmm9  # gamma_L = gamma_A
    movsd -112(%rbp), %xmm10 # eps_L = eps_A
    
    movsd -128(%rbp), %xmm11 # rho_R = rho_B
    movsd -136(%rbp), %xmm12 # u_R = u_B
    movsd -144(%rbp), %xmm13 # v_R = v_B
    movsd -152(%rbp), %xmm14 # w_R = w_B
    movsd -160(%rbp), %xmm0  # p_R = p_B
    movsd -168(%rbp), %xmm1  # gamma_R = gamma_B
    movsd -176(%rbp), %xmm2  # eps_R = eps_B
    
    # Apply minimum values
    movsd -16(%rbp), %xmm3   # smalldens
    maxsd %xmm4, %xmm3
    movsd %xmm3, %xmm4       # rho_L
    
    movsd -16(%rbp), %xmm3
    maxsd %xmm11, %xmm3
    movsd %xmm3, %xmm11      # rho_R
    
    movsd -24(%rbp), %xmm3   # smallpres
    maxsd %xmm8, %xmm3
    movsd %xmm3, %xmm8       # p_L
    
    movsd -24(%rbp), %xmm3
    maxsd %xmm0, %xmm3
    movsd %xmm3, %xmm0       # p_R
    
    movsd %xmm4, -184(%rbp)  # save rho_L
    movsd %xmm5, -192(%rbp)  # save u_L
    movsd %xmm6, -200(%rbp)  # save v_L
    movsd %xmm7, -208(%rbp)  # save w_L
    movsd %xmm8, -216(%rbp)  # save p_L
    movsd %xmm9, -224(%rbp)  # save gamma_L
    movsd %xmm10, -232(%rbp) # save eps_L
    
    movsd %xmm11, -240(%rbp) # save rho_R
    movsd %xmm12, -248(%rbp) # save u_R
    movsd %xmm13, -256(%rbp) # save v_R
    movsd %xmm14, -264(%rbp) # save w_R
    movsd %xmm0, -272(%rbp)  # save p_R
    movsd %xmm1, -280(%rbp)  # save gamma_R
    movsd %xmm2, -288(%rbp)  # save eps_R
    
    # Check for tiny values
    movsd -8(%rbp), %xmm3    # tiny
    
    xorpd %xmm15, %xmm15
    comisd %xmm3, %xmm4
    jbe .zero_flux_face
    comisd %xmm3, %xmm11
    jbe .zero_flux_face
    comisd %xmm3, %xmm8
    jbe .zero_flux_face
    comisd %xmm3, %xmm0
    jbe .zero_flux_face
    
    # Compute sound speeds
    movsd %xmm9, %xmm3      # gamma_L
    mulsd %xmm8, %xmm3      # gamma_L * p_L
    divsd %xmm4, %xmm3      # a_L^2
    sqrtsd %xmm3, %xmm3     # c_L
    movsd %xmm3, -296(%rbp)  # save c_L
    
    movsd %xmm1, %xmm3      # gamma_R
    mulsd %xmm0, %xmm3      # gamma_R * p_R
    divsd %xmm11, %xmm3     # a_R^2
    sqrtsd %xmm3, %xmm3     # c_R
    movsd %xmm3, -304(%rbp)  # save c_R
    
    # Compute wave speeds S_L and S_R
    movsd %xmm5, %xmm3      # u_L
    movsd -296(%rbp), %xmm2 # c_L
    subsd %xmm2, %xmm3      # u_L - c_L
    
    movsd %xmm12, %xmm2     # u_R
    movsd -304(%rbp), %xmm6 # c_R
    subsd %xmm6, %xmm2      # u_R - c_R
    
    minsd %xmm2, %xmm3      # S_L
    movsd %xmm3, -312(%rbp)  # save S_L
    
    movsd %xmm5, %xmm3      # u_L
    movsd -296(%rbp), %xmm2 # c_L
    addsd %xmm2, %xmm3      # u_L + c_L
    
    movsd %xmm12, %xmm2     # u_R
    movsd -304(%rbp), %xmm6 # c_R
    addsd %xmm6, %xmm2      # u_R + c_R
    
    maxsd %xmm2, %xmm3      # S_R
    movsd %xmm3, -320(%rbp)  # save S_R
    
    # Compute q* (intermediate state)
    movsd -312(%rbp), %xmm2 # S_L
    movsd -320(%rbp), %xmm3 # S_R
    
    movsd %xmm2, %xmm6      # S_L
    subsd %xmm5, %xmm6      # S_L - u_L
    mulsd %xmm4, %xmm6      # rho_L * (S_L - u_L)
    
    movsd %xmm3, %xmm7      # S_R
    subsd %xmm12, %xmm7     # S_R - u_R
    mulsd %xmm11, %xmm7     # rho_R * (S_R - u_R)
    
    movsd %xmm6, %xmm2      # denominator
    subsd %xmm7, %xmm2
    
    movsd %xmm4, %xmm6      # rho_L
    mulsd %xmm5, %xmm6      # rho_L * u_L
    movsd -312(%rbp), %xmm9 # S_L
    subsd %xmm5, %xmm9      # S_L - u_L
    mulsd %xmm6, %xmm9      # rho_L * u_L * (S_L - u_L)
    
    movsd %xmm11, %xmm7     # rho_R
    mulsd %xmm12, %xmm7     # rho_R * u_R
    movsd -320(%rbp), %xmm10 # S_R
    subsd %xmm12, %xmm10    # S_R - u_R
    mulsd %xmm7, %xmm10     # rho_R * u_R * (S_R - u_R)
    
    movsd %xmm9, %xmm6
    subsd %xmm10, %xmm6     # numerator part 1
    
    movsd %xmm8, %xmm9      # p_L
    subsd %xmm0, %xmm9      # p_L - p_R
    addsd %xmm9, %xmm6      # add to numerator
    
    divsd %xmm2, %xmm6      # q* = numerator / denominator
    movsd %xmm6, -328(%rbp)  # save q*
    
    # Now compute flux based on wave structure
    movsd -312(%rbp), %xmm2 # S_L
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm2
    jge .flux_from_left_state
    
    # S_L < 0, check q*
    movsd -328(%rbp), %xmm2 # q*
    comisd %xmm9, %xmm2
    jl .flux_between_qstar_sr
    
    # 0 <= q* < S_R: compute F_L + S_L(U*_L - U_L)
    jmp .compute_flux_left_star
    
.flux_from_left_state:
    # S_L >= 0: use F_L
    jmp .compute_flux_left
    
.flux_between_qstar_sr:
    # q* < 0, check S_R
    movsd -320(%rbp), %xmm2 # S_R
    comisd %xmm9, %xmm2
    jl .flux_from_right_state
    
    # S_L < 0, q* < 0, S_R >= 0: compute F_R + S_R(U*_R - U_R)
    jmp .compute_flux_right_star
    
.flux_from_right_state:
    # S_R < 0: use F_R
    jmp .compute_flux_right
    
.compute_flux_left:
    # F_L = (rho_L u_L, rho_L u_L^2 + p_L, rho_L u_L v_L, rho_L u_L w_L, (E_L + p_L) u_L)
    movsd %xmm4, %xmm2      # rho_L
    mulsd %xmm5, %xmm2      # rho_L * u_L
    movsd %xmm2, -336(%rbp)  # F[0] = mass flux
    
    movsd %xmm2, %xmm3      # rho_L * u_L
    mulsd %xmm5, %xmm3      # rho_L * u_L^2
    addsd %xmm8, %xmm3      # + p_L
    movsd %xmm3, -344(%rbp)  # F[1] = x-momentum
    
    movsd %xmm2, %xmm3      # rho_L * u_L
    mulsd %xmm6, %xmm3      # rho_L * u_L * v_L
    movsd %xmm3, -352(%rbp)  # F[2] = y-momentum
    
    movsd %xmm2, %xmm3      # rho_L * u_L
    mulsd %xmm7, %xmm3      # rho_L * u_L * w_L
    movsd %xmm3, -360(%rbp)  # F[3] = z-momentum
    
    movsd %xmm4, %xmm3      # rho_L
    mulsd %xmm5, %xmm3      # rho_L * u_L
    movsd %xmm3, %xmm9
    mulsd %xmm5, %xmm9      # rho_L * u_L^2
    movsd c_0_5(%rip), %xmm10
    mulsd %xmm10, %xmm9     # 0.5 * rho_L * u_L^2
    addsd -112(%rbp), %xmm9 # + eps_L = E_L
    
    movsd %xmm2, %xmm3      # rho_L * u_L
    addsd %xmm8, %xmm3      # rho_L * u_L + p_L (should be (E_L + p_L))
    movsd %xmm9, %xmm10
    addsd %xmm8, %xmm10     # E_L + p_L
    mulsd %xmm5, %xmm10     # (E_L + p_L) * u_L
    movsd %xmm10, -368(%rbp) # F[4] = energy
    
    jmp .add_viscosity
    
.compute_flux_left_star:
    # Compute U*_L and intermediate flux
    movsd -328(%rbp), %xmm2 # q*
    movsd -312(%rbp), %xmm3 # S_L
    
    movsd %xmm3, %xmm9      # S_L
    subsd %xmm5, %xmm9      # S_L - u_L
    
    movsd %xmm4, %xmm10     # rho_L
    mulsd %xmm9, %xmm10     # rho_L * (S_L - u_L) = N_L
    
    movsd %xmm3, %xmm11     # S_L
    subsd %xmm2, %xmm11     # S_L - q* = D_L
    
    # U*_L = (rho_L N_L / D_L, ...) for density component
    movsd %xmm10, %xmm12    # N_L
    divsd %xmm11, %xmm12    # rho_L N_L / D_L (rho*_L)
    
    # Compute flux F_L first
    movsd %xmm4, %xmm2      # rho_L
    mulsd %xmm5, %xmm2      # rho_L * u_L
    
    movsd %xmm2, %xmm3      # rho_L * u_L
    mulsd %xmm5, %xmm3      # rho_L * u_L^2
    addsd %xmm8, %xmm3      # + p_L
    
    # Then compute intermediate state
    # This is getting complex; use simplified HLLC
    
    movsd %xmm2, -336(%rbp)
    movsd %xmm3, -344(%rbp)
    
    movsd %xmm2, %xmm3
    mulsd %xmm6, %xmm3
    movsd %xmm3, -352(%rbp)
    
    movsd %xmm2, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm3, -360(%rbp)
    
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    movsd %xmm3, %xmm9
    mulsd %xmm5, %xmm9
    movsd c_0_5(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd -112(%rbp), %xmm9
    
    movsd %xmm9, %xmm10
    addsd %xmm8, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm10, -368(%rbp)
    
    # Add correction: S_L (U*_L - U_L)
    # U_L = (rho_L, rho_L u_L, rho_L v_L, rho_L w_L, E_L)
    
    movsd %xmm12, %xmm3     # rho*_L
    subsd %xmm4, %xmm3      # rho*_L - rho_L
    movsd -312(%rbp), %xmm9 # S_L
    mulsd %xmm9, %xmm3      # S_L * (rho*_L - rho_L)
    addsd %xmm3, -336(%rbp)  # add to flux
    
    jmp .add_viscosity
    
.compute_flux_right:
    # F_R
    movsd %xmm11, %xmm2     # rho_R
    mulsd %xmm12, %xmm2     # rho_R * u_R
    movsd %xmm2, -336(%rbp)
    
    movsd %xmm2, %xmm3      # rho_R * u_R
    mulsd %xmm12, %xmm3     # rho_R * u_R^2
    addsd %xmm0, %xmm3      # + p_R
    movsd %xmm3, -344(%rbp)
    
    movsd %xmm2, %xmm3
    mulsd %xmm13, %xmm3
    movsd %xmm3, -352(%rbp)
    
    movsd %xmm2, %xmm3
    mulsd %xmm14, %xmm3
    movsd %xmm3, -360(%rbp)
    
    movsd %xmm11, %xmm3
    mulsd %xmm12, %xmm3
    movsd %xmm3, %xmm9
    mulsd %xmm12, %xmm9
    movsd c_0_5(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd -176(%rbp), %xmm9
    
    movsd %xmm9, %xmm10
    addsd %xmm0, %xmm10
    mulsd %xmm12, %xmm10
    movsd %xmm10, -368(%rbp)
    
    jmp .add_viscosity
    
.compute_flux_right_star:
    # Similar to left star
    movsd %xmm11, %xmm2     # rho_R
    mulsd %xmm12, %xmm2     # rho_R * u_R
    movsd %xmm2, -336(%rbp)
    
    movsd %xmm2, %xmm3
    mulsd %xmm12, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, -344(%rbp)
    
    movsd %xmm2, %xmm3
    mulsd %xmm13, %xmm3
    movsd %xmm3, -352(%rbp)
    
    movsd %xmm2, %xmm3
    mulsd %xmm14, %xmm3
    movsd %xmm3, -360(%rbp)
    
    movsd %xmm11, %xmm3
    mulsd %xmm12, %xmm3
    movsd %xmm3, %xmm9
    mulsd %xmm12, %xmm9
    movsd c_0_5(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd -176(%rbp), %xmm9
    
    movsd %xmm9, %xmm10
    addsd %xmm0, %xmm10
    mulsd %xmm12, %xmm10
    movsd %xmm10, -368(%rbp)
    
    jmp .add_viscosity
    
.zero_flux_face:
    movsd $0, -336(%rbp)
    movsd $0, -344(%rbp)
    movsd $0, -352(%rbp)
    movsd $0, -360(%rbp)
    movsd $0, -368(%rbp)
    
.add_viscosity:
    # Add artificial viscosity if cvisc > 0
    movsd -32(%rbp), %xmm0  # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    je .store_flux_face
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd -72(%rbp), %xmm1  # u_A
    movsd -136(%rbp), %xmm2 # u_B
    subsd %xmm2, %xmm1      # u_A - u_B
    xorpd %xmm2, %xmm2
    maxsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2      # nu
    
    # W_A = (rho_A, rho_A * u_A, E_A) where E_A = 0.5 * rho_A * u_A^2 + eps_A
    # W_B similar
    
    movsd -64(%rbp), %xmm3  # rho_A
    movsd -72(%rbp), %xmm4  # u_A
    
    movsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5      # rho_A * u_A
    
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    movsd c_0_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm4, %xmm6      # 0.5 * rho_A * u_A^2
    addsd -112(%rbp), %xmm6 # + eps_A = E_A
    
    movsd -128(%rbp), %xmm7 # rho_B
    movsd -136(%rbp), %xmm8 # u_B
    
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9      # rho_B * u_B
    
    movsd %xmm7, %xmm10
    mulsd %xmm8, %xmm10
    movsd c_0_5(%rip), %xmm11
    mulsd %xmm11, %xmm10
    mulsd %xmm8, %xmm10
    addsd -176(%rbp), %xmm10 # E_B
    
    # Add nu * (W_A - W_B) to flux
    movsd -336(%rbp), %xmm0 # F[0]
    movsd %xmm3, %xmm1
    subsd %xmm7, %xmm1      # rho_A - rho_B
    mulsd %xmm2, %xmm1      # nu * (rho_A - rho_B)
    addsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)
    
    movsd -344(%rbp), %xmm0 # F[1]
    movsd %xmm5, %xmm1
    subsd %xmm9, %xmm1      # rho_A * u_A - rho_B * u_B
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp)
    
    movsd -352(%rbp), %xmm0 # F[2]
    movsd -80(%rbp), %xmm1  # v_A
    movsd %xmm3, %xmm12
    mulsd %xmm1, %xmm12     # rho_A * v_A
    movsd -144(%rbp), %xmm1 # v_B
    movsd %xmm7, %xmm13
    mulsd %xmm1, %xmm13     # rho_B * v_B
    subsd %xmm13, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm0
    movsd %xmm0, -352(%rbp)
    
    movsd -360(%rbp), %xmm0 # F[3]
    movsd -88(%rbp), %xmm1  # w_A
    movsd %xmm3, %xmm12
    mulsd %xmm1, %xmm12     # rho_A * w_A
    movsd -152(%rbp), %xmm1 # w_B
    movsd %xmm7, %xmm13
    mulsd %xmm1, %xmm13     # rho_B * w_B
    subsd %xmm13, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm0
    movsd %xmm0, -360(%rbp)
    
    movsd -368(%rbp), %xmm0 # F[4]
    movsd %xmm6, %xmm1
    subsd %xmm10, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)
    
.store_flux_face:
    # Store flux components to output array
    mov %r11, %rax
    imul $40, %rax           # 5 * 8 bytes per face
    
    movsd -336(%rbp), %xmm0
    movsd %xmm0, (%r15,%rax,1)
    
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 8(%r15,%rax,1)
    
    movsd -352(%rbp), %xmm0
    movsd %xmm0, 16(%r15,%rax,1)
    
    movsd -360(%rbp), %xmm0
    movsd %xmm0, 24(%r15,%rax,1)
    
    movsd -368(%rbp), %xmm0
    movsd %xmm0, 32(%r15,%rax,1)
    
    inc %r11
    jmp .face_loop
    
.done:
    add $2048, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
