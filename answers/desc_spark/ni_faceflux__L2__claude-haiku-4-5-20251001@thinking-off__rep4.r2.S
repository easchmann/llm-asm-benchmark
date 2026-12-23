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
    sub $256, %rsp
    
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
    imul $7, %rax               # * 7 variables per cell
    mov -288(%rbp), %rsi
    lea (%rsi, %rax, 8), %rsi   # q pointer for cell A
    
    movsd 0(%rsi), %xmm4        # rho_A
    movsd 8(%rsi), %xmm5        # u_A
    movsd 16(%rsi), %xmm6       # v_A
    movsd 24(%rsi), %xmm7       # w_A
    movsd 32(%rsi), %xmm8       # p_A
    movsd 40(%rsi), %xmm9       # gamma_A
    movsd 48(%rsi), %xmm10      # eps_A
    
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
    imul $7, %rax               # * 7 variables per cell
    mov -288(%rbp), %rsi
    lea (%rsi, %rax, 8), %rsi   # q pointer for cell B
    
    movsd 0(%rsi), %xmm4        # rho_B
    movsd 8(%rsi), %xmm5        # u_B
    movsd 16(%rsi), %xmm6       # v_B
    movsd 24(%rsi), %xmm7       # w_B
    movsd 32(%rsi), %xmm8       # p_B
    movsd 40(%rsi), %xmm9       # gamma_B
    movsd 48(%rsi), %xmm10      # eps_B
    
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
    
    # Check rho_A
    movsd -16(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    # Check p_A
    movsd -48(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    # Check rho_B
    movsd -72(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    # Check p_B
    movsd -104(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    # States are valid, compute wave speeds
    mov $1, %r13
    
    # a_L^2 = gamma_A * p_A / rho_A
    movsd -56(%rbp), %xmm0      # gamma_A
    mulsd -48(%rbp), %xmm0      # * p_A
    divsd -16(%rbp), %xmm0      # / rho_A
    sqrtsd %xmm0, %xmm0         # c_A
    movsd %xmm0, -128(%rbp)
    
    # a_R^2 = gamma_B * p_B / rho_B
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
    
    # ===== HLLC or Hybrid Riemann Solver =====
    mov -304(%rbp), %rax        # hybrid flag
    mov -296(%rbp), %rcx        # shock array
    
    # Check shock values
    mov %r12, %rbx
    sub $1, %rbx                # A = f - 1
    add $1, %rbx                # shock index for A
    mov (%rcx, %rbx, 8), %rbx   # shock[A+1]
    xor %r13, %r13
    test %rbx, %rbx
    jz .check_shock_B
    mov $1, %r13
.check_shock_B:
    mov %r12, %rbx
    add $1, %rbx                # shock index for B
    mov (%rcx, %rbx, 8), %rbx   # shock[B+1]
    test %rbx, %rbx
    jz .shock_check_done
    mov $1, %r13
.shock_check_done:
    # r13 = H (shock flag)
    
    # Check if hybrid and shock
    xor %r14, %r14              # use_hybrid = 0
    cmp $1, %rax
    jne .use_hllc
    cmp $1, %r13
    jne .use_hllc
    mov $1, %r14
    
.use_hllc:
    # ===== Simplified HLL flux =====
    # For now, use a basic approach
    
    movsd -144(%rbp), %xmm0     # S_L
    movsd -152(%rbp), %xmm1     # S_R
    
    xorpd %xmm2, %xmm2          # 0
    
    # Compute common velocity estimate
    movsd -16(%rbp), %xmm3      # rho_A
    movsd -24(%rbp), %xmm4      # u_A
    mulsd %xmm3, %xmm4
    movsd -72(%rbp), %xmm5      # rho_B
    movsd -80(%rbp), %xmm6      # u_B
    mulsd %xmm5, %xmm6
    
    movsd -48(%rbp), %xmm7      # p_A
    movsd -104(%rbp), %xmm8     # p_B
    
    subsd %xmm6, %xmm4
    addsd %xmm7, %xmm4
    subsd %xmm8, %xmm4
    
    movsd %xmm5, %xmm9
    movsd -80(%rbp), %xmm10
    subsd %xmm1, %xmm10
    mulsd %xmm10, %xmm9
    movsd -16(%rbp), %xmm10
    movsd -24(%rbp), %xmm11
    subsd %xmm0, %xmm11
    mulsd %xmm11, %xmm10
    subsd %xmm10, %xmm9
    
    divsd %xmm9, %xmm4          # q*
    movsd %xmm4, -160(%rbp)
    
    # Select flux based on wave speeds
    ucomisd %xmm2, %xmm0        # S_L >= 0?
    jae .flux_from_L
    
    ucomisd %xmm2, %xmm1        # S_R >= 0?
    jbe .flux_from_R
    
    # ----- Middle state flux computation -----
    # Use HLLC correction if available
    
    # Compute F_L (flux from left state)
    movsd -16(%rbp), %xmm0      # rho_A
    movsd -24(%rbp), %xmm1      # u_A
    movsd -48(%rbp), %xmm2      # p_A
    movsd -32(%rbp), %xmm3      # v_A
    movsd -40(%rbp), %xmm4      # w_A
    movsd -64(%rbp), %xmm5      # eps_A
    
    mulsd %xmm1, %xmm0          # rho_A * u_A
    movsd %xmm0, -168(%rbp)     # F_mass_L
    
    movsd -16(%rbp), %xmm6
    movsd -24(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm7, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -176(%rbp)     # F_u_L
    
    movsd -16(%rbp), %xmm6
    movsd -24(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -184(%rbp)     # F_v_L
    
    movsd -16(%rbp), %xmm6
    movsd -24(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -192(%rbp)     # F_w_L
    
    # E_A = (1/2) rho_A u_A^2 + eps_A
    movsd -16(%rbp), %xmm6
    movsd -24(%rbp), %xmm7
    mulsd %xmm7, %xmm7
    mulsd $0.5, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm5, %xmm8
    
    movsd %xmm8, %xmm6
    movsd -24(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm7, %xmm6
    movsd %xmm6, -200(%rbp)     # F_E_L
    
    jmp .compute_face_flux
    
.flux_from_L:
    # Use left state flux directly
    movsd -16(%rbp), %xmm0      # rho_A
    movsd -24(%rbp), %xmm1      # u_A
    movsd -48(%rbp), %xmm2      # p_A
    movsd -32(%rbp), %xmm3      # v_A
    movsd -40(%rbp), %xmm4      # w_A
    movsd -64(%rbp), %xmm5      # eps_A
    
    mulsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm6
    movsd -24(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm6, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, -176(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm6
    mulsd %xmm6, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, -184(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm6
    mulsd %xmm6, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, -192(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm6
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7
    mulsd $0.5, %xmm7
    mulsd %xmm7, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, %xmm7
    mulsd -24(%rbp), %xmm7
    addsd %xmm2, %xmm7
    mulsd -24(%rbp), %xmm7
    movsd %xmm7, -200(%rbp)
    
    jmp .compute_face_flux
    
.flux_from_R:
    # Use right state flux directly
    movsd -72(%rbp), %xmm0      # rho_B
    movsd -80(%rbp), %xmm1      # u_B
    movsd -104(%rbp), %xmm2     # p_B
    movsd -88(%rbp), %xmm3      # v_B
    movsd -96(%rbp), %xmm4      # w_B
    movsd -120(%rbp), %xmm5     # eps_B
    
    mulsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm6
    movsd -80(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm6, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, -176(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm6
    mulsd %xmm6, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, -184(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm6
    mulsd %xmm6, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, -192(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm6
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7
    mulsd $0.5, %xmm7
    mulsd %xmm7, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, %xmm7
    mulsd -80(%rbp), %xmm7
    addsd %xmm2, %xmm7
    mulsd -80(%rbp), %xmm7
    movsd %xmm7, -200(%rbp)
    
.compute_face_flux:
    # ===== Add artificial viscosity =====
    movsd -336(%rbp), %xmm0     # cvisc
    
    xorpd %xmm1, %xmm1
    movsd -24(%rbp), %xmm2      # u_A
    movsd -80(%rbp), %xmm3      # u_B
    subsd %xmm3, %xmm2
    maxsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2          # nu
    movsd %xmm2, -208(%rbp)
    
    # Add viscous terms
    movsd -168(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -72(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd -208(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)
    
    movsd -176(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -80(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd -208(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -176(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -88(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd -208(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -184(%rbp)
    
    movsd -192(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd -208(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)
    
    movsd -200(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    mulsd $0.5, %xmm3
    mulsd %xmm3, %xmm1
    movsd -64(%rbp), %xmm3
    addsd %xmm3, %xmm1
    
    movsd -72(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd $0.5, %xmm5
    mulsd %xmm5, %xmm3
    movsd -120(%rbp), %xmm5
    addsd %xmm5, %xmm3
    
    subsd %xmm3, %xmm1
    mulsd -208(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)
    
    jmp .zero_flux
    
.invalid_state:
    # Zero flux for invalid states
    xorpd %xmm0, %xmm0
    movsd %xmm0, -168(%rbp)
    movsd %xmm0, -176(%rbp)
    movsd %xmm0, -184(%rbp)
    movsd %xmm0, -192(%rbp)
    movsd %xmm0, -200(%rbp)
    
.zero_flux:
    # ===== Store flux to output array =====
    mov %r12, %rax
    imul $5, %rax
    mov -344(%rbp), %rsi
    lea (%rsi, %rax, 8), %rsi
    
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 0(%rsi)
    
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 8(%rsi)
    
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 16(%rsi)
    
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 24(%rsi)
    
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 32(%rsi)
    
    # Next face
    add $1, %r11
    jmp .face_loop
    
.done:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
