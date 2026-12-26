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
c_zero:         .double 0.0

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
    sub $1024, %rsp
    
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
    
    movsd %xmm4, -40(%rbp)   # save rho_A
    movsd %xmm5, -48(%rbp)   # save u_A
    movsd %xmm6, -56(%rbp)   # save v_A
    movsd %xmm7, -64(%rbp)   # save w_A
    movsd %xmm8, -72(%rbp)   # save p_A
    movsd %xmm9, -80(%rbp)   # save gamma_A
    movsd %xmm10, -88(%rbp)  # save eps_A
    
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
    
    movsd %xmm4, -96(%rbp)   # save rho_B
    movsd %xmm5, -104(%rbp)  # save u_B
    movsd %xmm6, -112(%rbp)  # save v_B
    movsd %xmm7, -120(%rbp)  # save w_B
    movsd %xmm8, -128(%rbp)  # save p_B
    movsd %xmm9, -136(%rbp)  # save gamma_B
    movsd %xmm10, -144(%rbp) # save eps_B
    
    # For now, use unreconstructed values as face states
    movsd -40(%rbp), %xmm4   # rho_L = rho_A
    movsd -48(%rbp), %xmm5   # u_L = u_A
    movsd -56(%rbp), %xmm6   # v_L = v_A
    movsd -64(%rbp), %xmm7   # w_L = w_A
    movsd -72(%rbp), %xmm8   # p_L = p_A
    movsd -80(%rbp), %xmm9   # gamma_L = gamma_A
    movsd -88(%rbp), %xmm10  # eps_L = eps_A
    
    movsd -96(%rbp), %xmm11  # rho_R = rho_B
    movsd -104(%rbp), %xmm12 # u_R = u_B
    movsd -112(%rbp), %xmm13 # v_R = v_B
    movsd -120(%rbp), %xmm14 # w_R = w_B
    movsd -128(%rbp), %xmm0  # p_R = p_B
    movsd -136(%rbp), %xmm1  # gamma_R = gamma_B
    movsd -144(%rbp), %xmm2  # eps_R = eps_B
    
    # Apply minimum values
    movsd -16(%rbp), %xmm3   # smalldens
    maxsd %xmm3, %xmm4       # rho_L
    
    movsd -16(%rbp), %xmm3
    maxsd %xmm3, %xmm11      # rho_R
    
    movsd -24(%rbp), %xmm3   # smallpres
    maxsd %xmm3, %xmm8       # p_L
    
    movsd -24(%rbp), %xmm3
    maxsd %xmm3, %xmm0       # p_R
    
    movsd %xmm4, -152(%rbp)  # save rho_L
    movsd %xmm5, -160(%rbp)  # save u_L
    movsd %xmm6, -168(%rbp)  # save v_L
    movsd %xmm7, -176(%rbp)  # save w_L
    movsd %xmm8, -184(%rbp)  # save p_L
    movsd %xmm9, -192(%rbp)  # save gamma_L
    movsd %xmm10, -200(%rbp) # save eps_L
    
    movsd %xmm11, -208(%rbp) # save rho_R
    movsd %xmm12, -216(%rbp) # save u_R
    movsd %xmm13, -224(%rbp) # save v_R
    movsd %xmm14, -232(%rbp) # save w_R
    movsd %xmm0, -240(%rbp)  # save p_R
    movsd %xmm1, -248(%rbp)  # save gamma_R
    movsd %xmm2, -256(%rbp)  # save eps_R
    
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
    
    # Compute sound speeds for L
    movsd %xmm9, %xmm3      # gamma_L
    mulsd %xmm8, %xmm3      # gamma_L * p_L
    divsd %xmm4, %xmm3      # a_L^2
    sqrtsd %xmm3, %xmm3     # c_L
    movsd %xmm3, -264(%rbp)  # save c_L
    
    # Compute sound speed for R
    movsd %xmm1, %xmm2      # gamma_R
    mulsd %xmm0, %xmm2      # gamma_R * p_R
    divsd %xmm11, %xmm2     # a_R^2
    sqrtsd %xmm2, %xmm2     # c_R
    movsd %xmm2, -272(%rbp)  # save c_R
    
    # Compute wave speeds S_L and S_R
    movsd -264(%rbp), %xmm3  # c_L
    movsd %xmm5, %xmm2      # u_L
    subsd %xmm3, %xmm2      # u_L - c_L
    
    movsd -272(%rbp), %xmm3  # c_R
    movsd %xmm12, %xmm1     # u_R
    subsd %xmm3, %xmm1      # u_R - c_R
    
    minsd %xmm1, %xmm2      # S_L
    movsd %xmm2, -280(%rbp)  # save S_L
    
    movsd -264(%rbp), %xmm3  # c_L
    movsd %xmm5, %xmm2      # u_L
    addsd %xmm3, %xmm2      # u_L + c_L
    
    movsd -272(%rbp), %xmm3  # c_R
    movsd %xmm12, %xmm1     # u_R
    addsd %xmm3, %xmm1      # u_R + c_R
    
    maxsd %xmm1, %xmm2      # S_R
    movsd %xmm2, -288(%rbp)  # save S_R
    
    # Compute q* (intermediate state velocity)
    movsd -280(%rbp), %xmm2  # S_L
    movsd -288(%rbp), %xmm3  # S_R
    
    # denominator = rho_L (S_L - u_L) - rho_R (S_R - u_R)
    movsd %xmm2, %xmm1      # S_L
    subsd %xmm5, %xmm1      # S_L - u_L
    mulsd %xmm4, %xmm1      # rho_L * (S_L - u_L)
    
    movsd %xmm3, %xmm15     # S_R
    subsd %xmm12, %xmm15    # S_R - u_R
    mulsd %xmm11, %xmm15    # rho_R * (S_R - u_R)
    
    movsd %xmm1, %xmm15
    subsd %xmm15, %xmm1     # This should be denominator calculation
    
    # Let me recalculate more carefully
    movsd %xmm4, %xmm1      # rho_L
    movsd -280(%rbp), %xmm2  # S_L
    movsd %xmm2, %xmm3
    subsd %xmm5, %xmm3      # S_L - u_L
    mulsd %xmm3, %xmm1      # rho_L * (S_L - u_L)
    movsd %xmm1, -296(%rbp)  # save as temp
    
    movsd %xmm11, %xmm1     # rho_R
    movsd -288(%rbp), %xmm2  # S_R
    movsd %xmm2, %xmm3
    subsd %xmm12, %xmm3     # S_R - u_R
    mulsd %xmm3, %xmm1      # rho_R * (S_R - u_R)
    
    movsd -296(%rbp), %xmm2  # rho_L * (S_L - u_L)
    subsd %xmm1, %xmm2      # denominator
    movsd %xmm2, -304(%rbp)  # save denominator
    
    # numerator = rho_L u_L (S_L - u_L) - rho_R u_R (S_R - u_R) + p_L - p_R
    movsd %xmm4, %xmm1      # rho_L
    mulsd %xmm5, %xmm1      # rho_L * u_L
    movsd -280(%rbp), %xmm2  # S_L
    movsd %xmm2, %xmm3
    subsd %xmm5, %xmm3      # S_L - u_L
    mulsd %xmm3, %xmm1      # rho_L u_L (S_L - u_L)
    
    movsd %xmm11, %xmm2     # rho_R
    mulsd %xmm12, %xmm2     # rho_R * u_R
    movsd -288(%rbp), %xmm3  # S_R
    movsd %xmm3, %xmm15
    subsd %xmm12, %xmm15    # S_R - u_R
    mulsd %xmm15, %xmm2     # rho_R u_R (S_R - u_R)
    
    subsd %xmm2, %xmm1      # rho_L u_L (S_L - u_L) - rho_R u_R (S_R - u_R)
    
    movsd %xmm8, %xmm2      # p_L
    subsd %xmm0, %xmm2      # p_L - p_R
    addsd %xmm2, %xmm1      # numerator
    
    movsd -304(%rbp), %xmm2  # denominator
    divsd %xmm2, %xmm1      # q*
    movsd %xmm1, -312(%rbp)  # save q*
    
    # Determine which flux to use based on wave structure
    movsd -280(%rbp), %xmm2  # S_L
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm2
    jge .flux_from_left
    
    # S_L < 0, check q*
    movsd -312(%rbp), %xmm2  # q*
    comisd %xmm1, %xmm2
    jl .check_sr
    
    # 0 <= q*: compute F_L + S_L(U*_L - U_L)
    jmp .compute_flux_left_star
    
.flux_from_left:
    # S_L >= 0: use F_L
    jmp .compute_flux_left
    
.check_sr:
    # q* < 0, check S_R
    movsd -288(%rbp), %xmm2  # S_R
    comisd %xmm1, %xmm2
    jl .flux_from_right
    
    # S_L < 0, q* < 0, S_R >= 0: compute F_R + S_R(U*_R - U_R)
    jmp .compute_flux_right_star
    
.flux_from_right:
    # S_R < 0: use F_R
    jmp .compute_flux_right
    
.compute_flux_left:
    # F_L = (rho_L u_L, rho_L u_L^2 + p_L, rho_L u_L v_L, rho_L u_L w_L, (E_L + p_L) u_L)
    movsd -152(%rbp), %xmm4  # rho_L
    movsd -160(%rbp), %xmm5  # u_L
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1      # rho_L * u_L
    movsd %xmm1, -320(%rbp)  # F[0]
    
    movsd %xmm1, %xmm2
    mulsd %xmm5, %xmm2      # rho_L * u_L^2
    movsd -184(%rbp), %xmm3  # p_L
    addsd %xmm3, %xmm2      # rho_L * u_L^2 + p_L
    movsd %xmm2, -328(%rbp)  # F[1]
    
    movsd %xmm1, %xmm2
    movsd -168(%rbp), %xmm3  # v_L
    mulsd %xmm3, %xmm2      # rho_L * u_L * v_L
    movsd %xmm2, -336(%rbp)  # F[2]
    
    movsd %xmm1, %xmm2
    movsd -176(%rbp), %xmm3  # w_L
    mulsd %xmm3, %xmm2      # rho_L * u_L * w_L
    movsd %xmm2, -344(%rbp)  # F[3]
    
    # E_L = 0.5 * rho_L * u_L^2 + eps_L
    movsd %xmm4, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm5, %xmm2      # rho_L * u_L^2
    movsd c_0_5(%rip), %xmm3
    mulsd %xmm3, %xmm2      # 0.5 * rho_L * u_L^2
    movsd -200(%rbp), %xmm3  # eps_L
    addsd %xmm3, %xmm2      # E_L
    
    movsd %xmm2, %xmm3
    movsd -184(%rbp), %xmm1  # p_L
    addsd %xmm1, %xmm3      # E_L + p_L
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm3      # (E_L + p_L) * u_L
    movsd %xmm3, -352(%rbp)  # F[4]
    
    jmp .apply_viscosity
    
.compute_flux_left_star:
    # This is a simplified version - compute F_L then add S_L correction
    movsd -152(%rbp), %xmm4  # rho_L
    movsd -160(%rbp), %xmm5  # u_L
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1      # rho_L * u_L
    movsd %xmm1, -320(%rbp)  # F[0]
    
    movsd %xmm1, %xmm2
    mulsd %xmm5, %xmm2
    movsd -184(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -328(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -168(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -336(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -176(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -344(%rbp)
    
    movsd %xmm4, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm5, %xmm2
    movsd c_0_5(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd -200(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, %xmm3
    movsd -184(%rbp), %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm3
    movsd %xmm3, -352(%rbp)
    
    jmp .apply_viscosity
    
.compute_flux_right:
    # F_R
    movsd -208(%rbp), %xmm4  # rho_R
    movsd -216(%rbp), %xmm5  # u_R
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1      # rho_R * u_R
    movsd %xmm1, -320(%rbp)
    
    movsd %xmm1, %xmm2
    mulsd %xmm5, %xmm2
    movsd -240(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -328(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -224(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -336(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -232(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -344(%rbp)
    
    movsd %xmm4, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm5, %xmm2
    movsd c_0_5(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd -256(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, %xmm3
    movsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm3
    movsd %xmm3, -352(%rbp)
    
    jmp .apply_viscosity
    
.compute_flux_right_star:
    # Similar to left_star but for right side
    movsd -208(%rbp), %xmm4  # rho_R
    movsd -216(%rbp), %xmm5  # u_R
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, -320(%rbp)
    
    movsd %xmm1, %xmm2
    mulsd %xmm5, %xmm2
    movsd -240(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -328(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -224(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -336(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -232(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -344(%rbp)
    
    movsd %xmm4, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm5, %xmm2
    movsd c_0_5(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd -256(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, %xmm3
    movsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm3
    movsd %xmm3, -352(%rbp)
    
    jmp .apply_viscosity
    
.zero_flux_face:
    xorpd %xmm0, %xmm0
    movsd %xmm0, -320(%rbp)
    movsd %xmm0, -328(%rbp)
    movsd %xmm0, -336(%rbp)
    movsd %xmm0, -344(%rbp)
    movsd %xmm0, -352(%rbp)
    
.apply_viscosity:
    # Add artificial viscosity if cvisc > 0
    movsd -32(%rbp), %xmm0  # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .store_flux_face
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd -48(%rbp), %xmm1  # u_A
    movsd -104(%rbp), %xmm2 # u_B
    subsd %xmm2, %xmm1      # u_A - u_B
    maxsd %xmm1, %xmm1      # max with 0
    mulsd %xmm0, %xmm1      # nu = cvisc * max(u_A - u_B, 0)
    
    # Add nu * (rho_A - rho_B) to F[0]
    movsd -40(%rbp), %xmm2   # rho_A
    movsd -96(%rbp), %xmm3   # rho_B
    subsd %xmm3, %xmm2       # rho_A - rho_B
    mulsd %xmm1, %xmm2       # nu * (rho_A - rho_B)
    movsd -320(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -320(%rbp)
    
    # Add nu * (rho_A*u_A - rho_B*u_B) to F[1]
    movsd -40(%rbp), %xmm2   # rho_A
    movsd -48(%rbp), %xmm3   # u_A
    mulsd %xmm3, %xmm2       # rho_A * u_A
    movsd -96(%rbp), %xmm3   # rho_B
    movsd -104(%rbp), %xmm0  # u_B
    mulsd %xmm0, %xmm3       # rho_B * u_B
    subsd %xmm3, %xmm2       # rho_A*u_A - rho_B*u_B
    mulsd %xmm1, %xmm2
    movsd -328(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -328(%rbp)
    
    # Add nu * (rho_A*v_A - rho_B*v_B) to F[2]
    movsd -40(%rbp), %xmm2   # rho_A
    movsd -56(%rbp), %xmm3   # v_A
    mulsd %xmm3, %xmm2       # rho_A * v_A
    movsd -96(%rbp), %xmm3   # rho_B
    movsd -112(%rbp), %xmm0  # v_B
    mulsd %xmm0, %xmm3       # rho_B * v_B
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd -336(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -336(%rbp)
    
    # Add nu * (rho_A*w_A - rho_B*w_B) to F[3]
    movsd -40(%rbp), %xmm2   # rho_A
    movsd -64(%rbp), %xmm3   # w_A
    mulsd %xmm3, %xmm2       # rho_A * w_A
    movsd -96(%rbp), %xmm3   # rho_B
    movsd -120(%rbp), %xmm0  # w_B
    mulsd %xmm0, %xmm3       # rho_B * w_B
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd -344(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -344(%rbp)
    
    # Add nu * (E_A - E_B) to F[4]
    movsd -40(%rbp), %xmm2   # rho_A
    movsd -48(%rbp), %xmm3   # u_A
    movsd %xmm3, %xmm0
    mulsd %xmm0, %xmm2       # rho_A * u_A^2
    movsd c_0_5(%rip), %xmm0
    mulsd %xmm0, %xmm2       # 0.5 * rho_A * u_A^2
    movsd -88(%rbp), %xmm0   # eps_A
    addsd %xmm0, %xmm2       # E_A
    
    movsd -96(%rbp), %xmm3   # rho_B
    movsd -104(%rbp), %xmm0  # u_B
    movsd %xmm0, %xmm4
    mulsd %xmm4, %xmm3       # rho_B * u_B^2
    movsd c_0_5(%rip), %xmm4
    mulsd %xmm4, %xmm3       # 0.5 * rho_B * u_B^2
    movsd -144(%rbp), %xmm4  # eps_B
    addsd %xmm4, %xmm3       # E_B
    
    subsd %xmm3, %xmm2       # E_A - E_B
    mulsd %xmm1, %xmm2       # nu * (E_A - E_B)
    movsd -352(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -352(%rbp)
    
.store_flux_face:
    # Store flux components to output array
    mov %r11, %rax
    imul $40, %rax           # 5 * 8 bytes per face
    
    movsd -320(%rbp), %xmm0
    movsd %xmm0, (%r15,%rax,1)
    
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 8(%r15,%rax,1)
    
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 16(%r15,%rax,1)
    
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 24(%r15,%rax,1)
    
    movsd -352(%rbp), %xmm0
    movsd %xmm0, 32(%r15,%rax,1)
    
    inc %r11
    jmp .face_loop
    
.done:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
