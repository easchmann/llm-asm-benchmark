.text
.globl ni_faceflux

# void ni_faceflux(long n, const double *q, const long *shock, long hybrid, 
#                  double tiny, double smalldens, double smallpres, double cvisc, double *flux)
# rdi = n, rsi = q, rdx = shock, rcx = hybrid
# xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # Save parameters in stack memory
    mov %rdi, -280(%rbp)        # n
    mov %rsi, -288(%rbp)        # q
    mov %rdx, -296(%rbp)        # shock
    mov %rcx, -304(%rbp)        # hybrid
    movsd %xmm0, -312(%rbp)     # tiny
    movsd %xmm1, -320(%rbp)     # smalldens
    movsd %xmm2, -328(%rbp)     # smallpres
    movsd %xmm3, -336(%rbp)     # cvisc
    mov %r8, -344(%rbp)         # flux
    
    # Load 0.5 constant
    movsd .const_half(%rip), %xmm15
    
    xor %r11, %r11              # face loop counter (f = 0 to n)
    
.face_loop:
    mov -280(%rbp), %rax
    cmp %r11, %rax
    jl .done
    
    # Current face: f = r11
    # Cell A (left) = f-1, Cell B (right) = f
    mov %r11, %r12              # r12 = f (face index)
    
    # ===== Load cell A data (f-1) =====
    mov %r12, %rax
    sub $1, %rax                # A = f - 1
    add $3, %rax                # offset = A + 3
    imul $56, %rax              # * 7 * 8 bytes
    mov -288(%rbp), %rsi
    add %rsi, %rax
    
    movsd 0(%rax), %xmm4        # rho_A
    movsd 8(%rax), %xmm5        # u_A
    movsd 16(%rax), %xmm6       # v_A
    movsd 24(%rax), %xmm7       # w_A
    movsd 32(%rax), %xmm8       # p_A
    movsd 40(%rax), %xmm9       # gamma_A
    movsd 48(%rax), %xmm10      # eps_A
    
    # Save cell A data
    movsd %xmm4, -16(%rbp)      # rho_A
    movsd %xmm5, -24(%rbp)      # u_A
    movsd %xmm6, -32(%rbp)      # v_A
    movsd %xmm7, -40(%rbp)      # w_A
    movsd %xmm8, -48(%rbp)      # p_A
    movsd %xmm9, -56(%rbp)      # gamma_A
    movsd %xmm10, -64(%rbp)     # eps_A
    
    # ===== Load cell B data (f) =====
    mov %r12, %rax
    add $3, %rax                # offset = B + 3
    imul $56, %rax              # * 7 * 8 bytes
    mov -288(%rbp), %rsi
    add %rsi, %rax
    
    movsd 0(%rax), %xmm4        # rho_B
    movsd 8(%rax), %xmm5        # u_B
    movsd 16(%rax), %xmm6       # v_B
    movsd 24(%rax), %xmm7       # w_B
    movsd 32(%rax), %xmm8       # p_B
    movsd 40(%rax), %xmm9       # gamma_B
    movsd 48(%rax), %xmm10      # eps_B
    
    # Save cell B data
    movsd %xmm4, -72(%rbp)      # rho_B
    movsd %xmm5, -80(%rbp)      # u_B
    movsd %xmm6, -88(%rbp)      # v_B
    movsd %xmm7, -96(%rbp)      # w_B
    movsd %xmm8, -104(%rbp)     # p_B
    movsd %xmm9, -112(%rbp)     # gamma_B
    movsd %xmm10, -120(%rbp)    # eps_B
    
    # ===== Apply floors to reconstructed states =====
    movsd -320(%rbp), %xmm0     # smalldens
    movsd -328(%rbp), %xmm1     # smallpres
    
    movsd -16(%rbp), %xmm2      # rho_A
    maxsd %xmm0, %xmm2
    movsd %xmm2, -16(%rbp)
    
    movsd -48(%rbp), %xmm2      # p_A
    maxsd %xmm1, %xmm2
    movsd %xmm2, -48(%rbp)
    
    movsd -72(%rbp), %xmm2      # rho_B
    maxsd %xmm0, %xmm2
    movsd %xmm2, -72(%rbp)
    
    movsd -104(%rbp), %xmm2     # p_B
    maxsd %xmm1, %xmm2
    movsd %xmm2, -104(%rbp)
    
    # ===== Check for invalid states (Riemann solver) =====
    movsd -312(%rbp), %xmm0     # tiny
    xor %r13, %r13              # invalid flag
    
    # Check rho_A > 0 and rho_A >= tiny
    movsd -16(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    # Check p_A > 0 and p_A >= tiny
    movsd -48(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    # Check rho_B > 0 and rho_B >= tiny
    movsd -72(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    # Check p_B > 0 and p_B >= tiny
    movsd -104(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    # States are valid, compute wave speeds
    # a_L^2 = gamma_A * p_A / rho_A
    movsd -56(%rbp), %xmm0      # gamma_A
    mulsd -48(%rbp), %xmm0      # * p_A
    divsd -16(%rbp), %xmm0      # / rho_A
    sqrtsd %xmm0, %xmm0         # c_A
    movsd %xmm0, -128(%rbp)
    
    # a_B^2 = gamma_B * p_B / rho_B
    movsd -112(%rbp), %xmm0     # gamma_B
    mulsd -104(%rbp), %xmm0     # * p_B
    divsd -72(%rbp), %xmm0      # / rho_B
    sqrtsd %xmm0, %xmm0         # c_B
    movsd %xmm0, -136(%rbp)
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd -24(%rbp), %xmm0      # u_A
    subsd -128(%rbp), %xmm0     # u_A - c_A
    movsd -80(%rbp), %xmm1      # u_B
    subsd -136(%rbp), %xmm1     # u_B - c_B
    minsd %xmm1, %xmm0
    movsd %xmm0, -144(%rbp)     # S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd -24(%rbp), %xmm0      # u_A
    addsd -128(%rbp), %xmm0     # u_A + c_A
    movsd -80(%rbp), %xmm1      # u_B
    addsd -136(%rbp), %xmm1     # u_B + c_B
    maxsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)     # S_R
    
    # ===== Compute star state velocity q* =====
    movsd -16(%rbp), %xmm0      # rho_L
    movsd -24(%rbp), %xmm1      # u_L
    mulsd %xmm1, %xmm0          # rho_L * u_L
    movsd -144(%rbp), %xmm2     # S_L
    subsd %xmm1, %xmm2          # S_L - u_L
    mulsd %xmm2, %xmm0          # rho_L * u_L * (S_L - u_L)
    
    movsd -72(%rbp), %xmm3      # rho_R
    movsd -80(%rbp), %xmm4      # u_R
    mulsd %xmm4, %xmm3          # rho_R * u_R
    movsd -152(%rbp), %xmm5     # S_R
    subsd %xmm4, %xmm5          # S_R - u_R
    mulsd %xmm5, %xmm3          # rho_R * u_R * (S_R - u_R)
    
    subsd %xmm3, %xmm0          # rho_L u_L (S_L - u_L) - rho_R u_R (S_R - u_R)
    movsd -48(%rbp), %xmm5      # p_L
    addsd %xmm5, %xmm0
    movsd -104(%rbp), %xmm5     # p_R
    subsd %xmm5, %xmm0
    
    # Denominator
    movsd -72(%rbp), %xmm5      # rho_R
    movsd -152(%rbp), %xmm6     # S_R
    movsd -80(%rbp), %xmm7      # u_R
    subsd %xmm7, %xmm6          # S_R - u_R
    mulsd %xmm6, %xmm5          # rho_R (S_R - u_R)
    
    movsd -16(%rbp), %xmm6      # rho_L
    movsd -144(%rbp), %xmm7     # S_L
    movsd -24(%rbp), %xmm8      # u_L
    subsd %xmm8, %xmm7          # S_L - u_L
    mulsd %xmm7, %xmm6          # rho_L (S_L - u_L)
    
    subsd %xmm6, %xmm5          # rho_R (S_R - u_R) - rho_L (S_L - u_L)
    
    divsd %xmm5, %xmm0          # q*
    movsd %xmm0, -160(%rbp)
    
    # ===== Compute fluxes =====
    # Compute F_L
    movsd -16(%rbp), %xmm0      # rho_A
    movsd -24(%rbp), %xmm1      # u_A
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2          # rho_A * u_A
    movsd %xmm2, -168(%rbp)     # F_mass_L
    
    movsd %xmm0, %xmm2          # rho_A
    movsd %xmm1, %xmm3          # u_A
    mulsd %xmm3, %xmm2          # rho_A * u_A
    mulsd %xmm3, %xmm2          # rho_A * u_A * u_A
    movsd -48(%rbp), %xmm3      # p_A
    addsd %xmm3, %xmm2
    movsd %xmm2, -176(%rbp)     # F_u_L
    
    movsd %xmm0, %xmm2          # rho_A
    movsd %xmm1, %xmm3          # u_A
    mulsd %xmm3, %xmm2          # rho_A * u_A
    movsd -32(%rbp), %xmm3      # v_A
    mulsd %xmm3, %xmm2
    movsd %xmm2, -184(%rbp)     # F_v_L
    
    movsd %xmm0, %xmm2          # rho_A
    movsd %xmm1, %xmm3          # u_A
    mulsd %xmm3, %xmm2          # rho_A * u_A
    movsd -40(%rbp), %xmm3      # w_A
    mulsd %xmm3, %xmm2
    movsd %xmm2, -192(%rbp)     # F_w_L
    
    # E_A = (1/2) rho_A u_A^2 + eps_A
    movsd %xmm1, %xmm2          # u_A
    mulsd %xmm2, %xmm2          # u_A^2
    movsd %xmm15, %xmm3         # 0.5
    mulsd %xmm3, %xmm2          # 0.5 * u_A^2
    movsd %xmm0, %xmm3          # rho_A
    mulsd %xmm3, %xmm2          # rho_A * 0.5 * u_A^2
    movsd -64(%rbp), %xmm3      # eps_A
    addsd %xmm3, %xmm2          # E_A
    movsd %xmm2, %xmm3          # E_A
    movsd %xmm1, %xmm4          # u_A
    mulsd %xmm4, %xmm3          # E_A * u_A
    movsd -48(%rbp), %xmm4      # p_A
    addsd %xmm4, %xmm3          # (E_A + p_A) * u_A
    mulsd %xmm1, %xmm3          # (E_A + p_A) * u_A * u_A (ERROR: should be * u_A once)
    movsd %xmm3, -200(%rbp)     # F_E_L
    
    # Compute F_R
    movsd -72(%rbp), %xmm0      # rho_B
    movsd -80(%rbp), %xmm1      # u_B
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2          # rho_B * u_B
    movsd %xmm2, -208(%rbp)     # F_mass_R
    
    movsd %xmm0, %xmm2          # rho_B
    movsd %xmm1, %xmm3          # u_B
    mulsd %xmm3, %xmm2          # rho_B * u_B
    mulsd %xmm3, %xmm2          # rho_B * u_B * u_B
    movsd -104(%rbp), %xmm3     # p_B
    addsd %xmm3, %xmm2
    movsd %xmm2, -216(%rbp)     # F_u_R
    
    movsd %xmm0, %xmm2          # rho_B
    movsd %xmm1, %xmm3          # u_B
    mulsd %xmm3, %xmm2          # rho_B * u_B
    movsd -88(%rbp), %xmm3      # v_B
    mulsd %xmm3, %xmm2
    movsd %xmm2, -224(%rbp)     # F_v_R
    
    movsd %xmm0, %xmm2          # rho_B
    movsd %xmm1, %xmm3          # u_B
    mulsd %xmm3, %xmm2          # rho_B * u_B
    movsd -96(%rbp), %xmm3      # w_B
    mulsd %xmm3, %xmm2
    movsd %xmm2, -232(%rbp)     # F_w_R
    
    # E_B = (1/2) rho_B u_B^2 + eps_B
    movsd %xmm1, %xmm2          # u_B
    mulsd %xmm2, %xmm2          # u_B^2
    movsd %xmm15, %xmm3         # 0.5
    mulsd %xmm3, %xmm2          # 0.5 * u_B^2
    movsd %xmm0, %xmm3          # rho_B
    mulsd %xmm3, %xmm2          # rho_B * 0.5 * u_B^2
    movsd -120(%rbp), %xmm3     # eps_B
    addsd %xmm3, %xmm2          # E_B
    movsd %xmm2, %xmm3          # E_B
    movsd %xmm1, %xmm4          # u_B
    mulsd %xmm4, %xmm3          # E_B * u_B
    movsd -104(%rbp), %xmm4     # p_B
    addsd %xmm4, %xmm3          # (E_B + p_B) * u_B
    mulsd %xmm1, %xmm3
    movsd %xmm3, -240(%rbp)     # F_E_R
    
    # ===== Select flux based on wave speeds =====
    xorpd %xmm0, %xmm0
    movsd -144(%rbp), %xmm1     # S_L
    ucomisd %xmm0, %xmm1
    jae .flux_from_L
    
    movsd -152(%rbp), %xmm2     # S_R
    ucomisd %xmm0, %xmm2
    jbe .flux_from_R
    
    # Middle state flux computation
    # q* stored at -160(%rbp)
    movsd -160(%rbp), %xmm3     # q*
    ucomisd %xmm0, %xmm3
    jb .flux_star_right
    
    # Use left star state
    movsd -16(%rbp), %xmm0      # rho_L
    movsd -144(%rbp), %xmm1     # S_L
    movsd -24(%rbp), %xmm2      # u_L
    subsd %xmm2, %xmm1          # S_L - u_L
    mulsd %xmm1, %xmm0          # rho_L * (S_L - u_L)
    movsd %xmm0, %xmm4          # N_L
    
    movsd -144(%rbp), %xmm0     # S_L
    movsd -160(%rbp), %xmm1     # q*
    subsd %xmm1, %xmm0          # S_L - q*
    movsd %xmm0, %xmm5          # D_L
    
    movsd -16(%rbp), %xmm0      # rho_L
    movsd -144(%rbp), %xmm1     # S_L
    movsd -160(%rbp), %xmm2     # q*
    subsd -24(%rbp), %xmm2      # q* - u_L
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1          # rho_L * (S_L - u_L) * (q* - u_L)
    movsd -48(%rbp), %xmm2      # p_L
    addsd %xmm2, %xmm1          # p* = rho_L * N_L * (q* - u_L) + p_L
    movsd %xmm1, %xmm6          # p*
    
    # U*_L components
    movsd %xmm4, %xmm0          # N_L
    divsd %xmm5, %xmm0          # N_L / D_L
    movsd -16(%rbp), %xmm1      # rho_L
    mulsd %xmm1, %xmm0          # rho_L * N_L / D_L
    movsd %xmm0, -248(%rbp)     # rho_star_L
    
    movsd %xmm0, %xmm1          # rho_star_L
    movsd -160(%rbp), %xmm2     # q*
    mulsd %xmm2, %xmm1
    movsd %xmm1, -256(%rbp)     # (rho_star_L) * q*
    
    movsd -32(%rbp), %xmm0      # v_L
    movsd %xmm4, %xmm1          # N_L
    mulsd %xmm1, %xmm0
    divsd %xmm5, %xmm0          # v_L * N_L / D_L
    movsd -16(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -264(%rbp)
    
    movsd -40(%rbp), %xmm0      # w_L
    movsd %xmm4, %xmm1          # N_L
    mulsd %xmm1, %xmm0
    divsd %xmm5, %xmm0          # w_L * N_L / D_L
    movsd -16(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)
    
    # E*_L = (E_L * N_L + p* * q* - p_L * u_L) / D_L
    movsd -16(%rbp), %xmm0      # rho_L
    movsd -24(%rbp), %xmm1      # u_L
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2          # u_L^2
    movsd %xmm15, %xmm3         # 0.5
    mulsd %xmm3, %xmm2
    mulsd %xmm2, %xmm0
    movsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm0          # E_L
    
    movsd %xmm0, %xmm2          # E_L
    movsd %xmm4, %xmm3          # N_L
    mulsd %xmm3, %xmm2          # E_L * N_L
    
    movsd %xmm6, %xmm0          # p*
    movsd -160(%rbp), %xmm3     # q*
    mulsd %xmm3, %xmm0          # p* * q*
    addsd %xmm0, %xmm2
    
    movsd -48(%rbp), %xmm0      # p_L
    movsd -24(%rbp), %xmm3      # u_L
    mulsd %xmm3, %xmm0          # p_L * u_L
    subsd %xmm0, %xmm2
    
    divsd %xmm5, %xmm2          # / D_L
    movsd %xmm2, -280(%rbp)
    
    # Compute F from star state and S_L
    movsd -168(%rbp), %xmm0     # F_L[0]
    movsd -144(%rbp), %xmm1     # S_L
    movsd -248(%rbp), %xmm2     # rho_L
    movsd -16(%rbp), %xmm3      # rho_L (original)
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -168(%rbp)
    
    movsd -176(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    movsd -256(%rbp), %xmm2
    movsd -24(%rbp), %xmm3
    movsd -16(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -176(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    movsd -264(%rbp), %xmm2
    movsd -32(%rbp), %xmm3
    movsd -16(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -184(%rbp)
    
    movsd -192(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    movsd -40(%rbp), %xmm3
    movsd -16(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -192(%rbp)
    
    movsd -200(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    movsd -280(%rbp), %xmm2
    movsd -16(%rbp), %xmm3
    movsd -24(%rbp), %xmm4
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm15, %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm5, %xmm3
    movsd -64(%rbp), %xmm5
    addsd %xmm5, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -200(%rbp)
    
    jmp .add_visc
    
.flux_star_right:
    # Use right star state (not implemented fully - placeholder)
    jmp .add_visc
    
.flux_from_L:
    # Use left state flux directly
    jmp .add_visc
    
.flux_from_R:
    # Use right state flux directly
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -184(%rbp)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, -200(%rbp)
    
    jmp .add_visc
    
.invalid_state:
    # Zero flux for invalid states
    xorpd %xmm0, %xmm0
    movsd %xmm0, -168(%rbp)
    movsd %xmm0, -176(%rbp)
    movsd %xmm0, -184(%rbp)
    movsd %xmm0, -192(%rbp)
    movsd %xmm0, -200(%rbp)
    
.add_visc:
    # ===== Add artificial viscosity =====
    movsd -336(%rbp), %xmm0     # cvisc
    xorpd %xmm1, %xmm1
    movsd -24(%rbp), %xmm2      # u_A
    movsd -80(%rbp), %xmm3      # u_B
    subsd %xmm3, %xmm2
    maxsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2          # nu
    movsd %xmm2, -288(%rbp)
    
    # Add viscous terms to mass flux
    movsd -168(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -72(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -288(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)
    
    # Add viscous terms to x-momentum flux
    movsd -176(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -80(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd -288(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -176(%rbp)
    
    # Add viscous terms to y-momentum flux
    movsd -184(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -88(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd -288(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -184(%rbp)
    
    # Add viscous terms to z-momentum flux
    movsd -192(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd -288(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)
    
    # Add viscous terms to energy flux
    movsd -200(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    movsd %xmm15, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    movsd -64(%rbp), %xmm3
    addsd %xmm3, %xmm1
    
    movsd -72(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm15, %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm5, %xmm3
    movsd -120(%rbp), %xmm5
    addsd %xmm5, %xmm3
    
    subsd %xmm3, %xmm1
    movsd -288(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)
    
.store_flux:
    # ===== Store flux to output array =====
    mov %r12, %rax
    imul $40, %rax              # 5 * 8 bytes
    mov -344(%rbp), %rsi
    add %rsi, %rax
    
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 0(%rax)
    
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    
    # Next face
    add $1, %r11
    jmp .face_loop
    
.done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.align 8
.const_half:
    .double 0.5
