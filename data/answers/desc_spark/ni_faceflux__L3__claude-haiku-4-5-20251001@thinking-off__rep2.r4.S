.section .text
.globl ni_faceflux

# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                   double tiny, double smalldens, double smallpres,
#                   double cvisc, double *flux)
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# xmm0 = tiny
# xmm1 = smalldens
# xmm2 = smallpres
# xmm3 = cvisc
# r8 = flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $2048, %rsp
    and $-16, %rsp
    
    # Save parameters on stack
    mov %rdi, -8(%rbp)           # n
    mov %rsi, -16(%rbp)          # q
    mov %rdx, -24(%rbp)          # shock
    mov %rcx, -32(%rbp)          # hybrid
    movsd %xmm0, -40(%rbp)       # tiny
    movsd %xmm1, -48(%rbp)       # smalldens
    movsd %xmm2, -56(%rbp)       # smallpres
    movsd %xmm3, -64(%rbp)       # cvisc
    mov %r8, -72(%rbp)           # flux
    
    # Main loop: process faces 0 to n
    mov $0, %r9                  # face f
    mov -16(%rbp), %rsi          # q pointer
    mov -72(%rbp), %r8           # flux pointer
    
.face_loop:
    mov -8(%rbp), %rax
    cmp %r9, %rax
    jle .exit
    
    # Get indices for cells f-1 and f
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    mov %rax, %r10               # index of cell f-1
    
    mov %r9, %rax
    add $3, %rax
    mov %rax, %r11               # index of cell f
    
    # Load left state (cell f-1)
    mov %r10, %rax
    imul $56, %rax
    movsd (%rsi,%rax), %xmm4     # rho_L
    movsd 8(%rsi,%rax), %xmm5    # u_L
    movsd 16(%rsi,%rax), %xmm6   # v_L
    movsd 24(%rsi,%rax), %xmm7   # w_L
    movsd 32(%rsi,%rax), %xmm8   # p_L
    movsd 40(%rsi,%rax), %xmm9   # gamma_L
    movsd 48(%rsi,%rax), %xmm10  # e_L
    
    movsd %xmm4, -80(%rbp)
    movsd %xmm5, -88(%rbp)
    movsd %xmm6, -96(%rbp)
    movsd %xmm7, -104(%rbp)
    movsd %xmm8, -112(%rbp)
    movsd %xmm9, -120(%rbp)
    movsd %xmm10, -128(%rbp)
    
    # Load right state (cell f)
    mov %r11, %rax
    imul $56, %rax
    movsd (%rsi,%rax), %xmm4     # rho_R
    movsd 8(%rsi,%rax), %xmm5    # u_R
    movsd 16(%rsi,%rax), %xmm6   # v_R
    movsd 24(%rsi,%rax), %xmm7   # w_R
    movsd 32(%rsi,%rax), %xmm8   # p_R
    movsd 40(%rsi,%rax), %xmm9   # gamma_R
    movsd 48(%rsi,%rax), %xmm10  # e_R
    
    movsd %xmm4, -136(%rbp)
    movsd %xmm5, -144(%rbp)
    movsd %xmm6, -152(%rbp)
    movsd %xmm7, -160(%rbp)
    movsd %xmm8, -168(%rbp)
    movsd %xmm9, -176(%rbp)
    movsd %xmm10, -184(%rbp)
    
    # Check tiny: min(rho_L, rho_R, p_L, p_R) < tiny
    movsd -80(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    comisd %xmm1, %xmm0
    ja .use_rho_R_tiny
    jmp .check_p_L_tiny
.use_rho_R_tiny:
    movsd %xmm1, %xmm0
.check_p_L_tiny:
    movsd -112(%rbp), %xmm1
    comisd %xmm1, %xmm0
    ja .use_p_L_tiny
    jmp .check_p_R_tiny
.use_p_L_tiny:
    movsd %xmm1, %xmm0
.check_p_R_tiny:
    movsd -168(%rbp), %xmm1
    comisd %xmm1, %xmm0
    ja .use_p_R_tiny
    jmp .compare_tiny
.use_p_R_tiny:
    movsd %xmm1, %xmm0
.compare_tiny:
    movsd -40(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    ja .zero_flux_face
    
    # Apply smalldens and smallpres to left state
    movsd -48(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jae .smalldens_left_ok
    movsd %xmm0, -80(%rbp)
.smalldens_left_ok:
    
    # Apply smalldens to right state
    movsd -48(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jae .smalldens_right_ok
    movsd %xmm0, -136(%rbp)
.smalldens_right_ok:
    
    # Apply smallpres to left state
    movsd -56(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jae .smallpres_left_ok
    movsd %xmm0, -112(%rbp)
.smallpres_left_ok:
    
    # Apply smallpres to right state
    movsd -56(%rbp), %xmm0
    movsd -168(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jae .smallpres_right_ok
    movsd %xmm0, -168(%rbp)
.smallpres_right_ok:
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd -120(%rbp), %xmm0      # gamma_L
    movsd -112(%rbp), %xmm1      # p_L
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1       # rho_L
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -192(%rbp)      # c_L
    
    movsd -176(%rbp), %xmm0      # gamma_R
    movsd -168(%rbp), %xmm1      # p_R
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1      # rho_R
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -200(%rbp)      # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -88(%rbp), %xmm0       # u_L
    movsd -192(%rbp), %xmm1      # c_L
    subsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm1      # u_R
    movsd -200(%rbp), %xmm2      # c_R
    subsd %xmm2, %xmm1
    comisd %xmm0, %xmm1
    jbe .sl_is_left
    movsd %xmm1, %xmm0
.sl_is_left:
    movsd %xmm0, -208(%rbp)      # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -88(%rbp), %xmm0       # u_L
    movsd -192(%rbp), %xmm1      # c_L
    addsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm1      # u_R
    movsd -200(%rbp), %xmm2      # c_R
    addsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jae .sr_is_left
    movsd %xmm1, %xmm0
.sr_is_left:
    movsd %xmm0, -216(%rbp)      # SR
    
    # Compute left conserved vector and physical flux
    movsd -80(%rbp), %xmm0       # rho_L
    movsd -88(%rbp), %xmm1       # u_L
    movsd -96(%rbp), %xmm2       # v_L
    movsd -104(%rbp), %xmm3      # w_L
    movsd -112(%rbp), %xmm4      # p_L
    movsd -128(%rbp), %xmm5      # e_L
    
    # Mass flux
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -224(%rbp)      # F_L[0] = rho*u
    
    # Momentum x flux
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -232(%rbp)      # F_L[1] = rho*u^2 + p
    
    # Momentum y flux
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -240(%rbp)      # F_L[2] = rho*u*v
    
    # Momentum z flux
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -248(%rbp)      # F_L[3] = rho*u*w
    
    # Energy flux: (E + p)*u where E = 0.5*rho*(u^2+v^2+w^2) + e
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    mulsd .const_half(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6           # E_L = 0.5*rho*(u^2+v^2+w^2) + e
    addsd %xmm4, %xmm6           # E_L + p
    mulsd %xmm1, %xmm6
    movsd %xmm6, -256(%rbp)      # F_L[4]
    
    # Compute right conserved vector and physical flux
    movsd -136(%rbp), %xmm0      # rho_R
    movsd -144(%rbp), %xmm1      # u_R
    movsd -152(%rbp), %xmm2      # v_R
    movsd -160(%rbp), %xmm3      # w_R
    movsd -168(%rbp), %xmm4      # p_R
    movsd -184(%rbp), %xmm5      # e_R
    
    # Mass flux
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -264(%rbp)      # F_R[0]
    
    # Momentum x flux
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -272(%rbp)      # F_R[1]
    
    # Momentum y flux
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -280(%rbp)      # F_R[2]
    
    # Momentum z flux
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -288(%rbp)      # F_R[3]
    
    # Energy flux
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    mulsd .const_half(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6           # E_R
    addsd %xmm4, %xmm6           # E_R + p
    mulsd %xmm1, %xmm6
    movsd %xmm6, -296(%rbp)      # F_R[4]
    
    # Choose flux based on wave speeds
    movsd -208(%rbp), %xmm0      # SL
    movsd -216(%rbp), %xmm1      # SR
    xorpd %xmm2, %xmm2
    
    ucomisd %xmm0, %xmm2
    jae .use_left
    
    ucomisd %xmm1, %xmm2
    jb .use_hll
    
.use_right:
    movsd -264(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    jmp .apply_visc
    
.use_left:
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    jmp .apply_visc
    
.use_hll:
    # Use HLL solver for all 5 components
    movsd -224(%rbp), %xmm0      # F_L[0]
    movsd -264(%rbp), %xmm1      # F_R[0]
    subsd %xmm1, %xmm0
    
    # Conserved vectors: U_L = [rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L]
    movsd -80(%rbp), %xmm1       # rho_L
    movsd -88(%rbp), %xmm2       # u_L
    movsd -96(%rbp), %xmm3       # v_L
    movsd -104(%rbp), %xmm4      # w_L
    
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    mulsd .const_half(%rip), %xmm5
    mulsd %xmm1, %xmm5
    addsd -128(%rbp), %xmm5      # E_L
    
    # Conserved R
    movsd -136(%rbp), %xmm6      # rho_R
    movsd -144(%rbp), %xmm7      # u_R
    
    movsd %xmm7, %xmm11
    mulsd %xmm7, %xmm11
    movsd -152(%rbp), %xmm12
    movsd %xmm12, %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm11
    movsd -160(%rbp), %xmm12
    movsd %xmm12, %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm11
    mulsd .const_half(%rip), %xmm11
    mulsd %xmm6, %xmm11
    addsd -184(%rbp), %xmm11     # E_R
    
    # dU = U_R - U_L
    movsd %xmm6, %xmm12
    subsd %xmm1, %xmm12          # rho_R - rho_L
    
    movsd -208(%rbp), %xmm13     # SL
    movsd -216(%rbp), %xmm14     # SR
    movsd %xmm13, %xmm15
    mulsd %xmm14, %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm0
    
    subsd %xmm13, %xmm14
    divsd %xmm14, %xmm0
    movsd %xmm0, -304(%rbp)
    
    # Similar for other components
    movsd -232(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1           # rho_L * u_L
    
    movsd -136(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    mulsd %xmm3, %xmm2           # rho_R * u_R
    subsd %xmm1, %xmm2
    
    movsd -208(%rbp), %xmm1
    movsd -216(%rbp), %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm0
    
    movsd -208(%rbp), %xmm1
    movsd -216(%rbp), %xmm3
    movsd %xmm3, %xmm4
    subsd %xmm1, %xmm4
    divsd %xmm4, %xmm0
    movsd %xmm0, -312(%rbp)
    
    # y momentum
    movsd -240(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    
    movsd -136(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    movsd -152(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm3, %xmm4
    
    movsd -208(%rbp), %xmm1
    movsd -216(%rbp), %xmm3
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    
    movsd -208(%rbp), %xmm1
    movsd -216(%rbp), %xmm3
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, -320(%rbp)
    
    # z momentum
    movsd -248(%rbp), %xmm0
    movsd -288(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    
    movsd -136(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    movsd -160(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm3, %xmm4
    
    movsd -208(%rbp), %xmm1
    movsd -216(%rbp), %xmm3
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    
    movsd -208(%rbp), %xmm1
    movsd -216(%rbp), %xmm3
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, -328(%rbp)
    
    # energy
    movsd -256(%rbp), %xmm0
    movsd -296(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm4
    movsd -128(%rbp), %xmm5
    
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    mulsd .const_half(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm5, %xmm6
    
    movsd -136(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    movsd -152(%rbp), %xmm3
    movsd -160(%rbp), %xmm4
    movsd -184(%rbp), %xmm5
    
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm3, %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm7
    movsd %xmm4, %xmm11
    mulsd %xmm4, %xmm11
    addsd %xmm11, %xmm7
    mulsd .const_half(%rip), %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm5, %xmm7
    
    subsd %xmm6, %xmm7
    
    movsd -208(%rbp), %xmm1
    movsd -216(%rbp), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm0
    
    movsd -208(%rbp), %xmm1
    movsd -216(%rbp), %xmm2
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, -336(%rbp)
    
.apply_visc:
    # Step 4: Viscosity
    movsd -64(%rbp), %xmm0
    ucomisd .const_zero(%rip), %xmm0
    je .store_flux_face
    
    # Get cell indices
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    mov %rax, %r10
    
    mov %r9, %rax
    add $3, %rax
    mov %rax, %r11
    
    # Load A state (cell f-1)
    mov %r10, %rax
    imul $56, %rax
    movsd (%rsi,%rax), %xmm0     # rho_A
    movsd 8(%rsi,%rax), %xmm1    # u_A
    movsd 16(%rsi,%rax), %xmm2   # v_A
    movsd 24(%rsi,%rax), %xmm3   # w_A
    movsd 48(%rsi,%rax), %xmm4   # e_A
    
    # Load B state (cell f)
    mov %r11, %rax
    imul $56, %rax
    movsd 8(%rsi,%rax), %xmm5    # u_B
    movsd (%rsi,%rax), %xmm8     # rho_B
    movsd 16(%rsi,%rax), %xmm9   # v_B
    movsd 24(%rsi,%rax), %xmm10  # w_B
    movsd 48(%rsi,%rax), %xmm11  # e_B
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    jbe .nu_is_zero
    movsd %xmm6, %xmm7
.nu_is_zero:
    
    movsd -64(%rbp), %xmm6
    mulsd %xmm7, %xmm6           # nu
    
    # Compute E_A
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm7
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm7
    mulsd .const_half(%rip), %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm4, %xmm7           # E_A
    
    # Compute E_B
    movsd %xmm5, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm9, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    mulsd .const_half(%rip), %xmm12
    mulsd %xmm8, %xmm12
    addsd %xmm11, %xmm12         # E_B
    
    # Viscous contribution: nu * (U_A - U_B)
    # rho component: nu * (rho_A - rho_B)
    movsd %xmm0, %xmm13
    subsd %xmm8, %xmm13
    mulsd %xmm6, %xmm13
    movsd -304(%rbp), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -304(%rbp)
    
    # u component: nu * (rho_A*u_A - rho_B*u_B)
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm5, %xmm14
    subsd %xmm14, %xmm13
    mulsd %xmm6, %xmm13
    movsd -312(%rbp), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -312(%rbp)
    
    # v component: nu * (rho_A*v_A - rho_B*v_B)
    movsd %xmm0, %xmm13
    mulsd %xmm2, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm13
    mulsd %xmm6, %xmm13
    movsd -320(%rbp), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -320(%rbp)
    
    # w component: nu * (rho_A*w_A - rho_B*w_B)
    movsd %xmm0, %xmm13
    mulsd %xmm3, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    subsd %xmm14, %xmm13
    mulsd %xmm6, %xmm13
    movsd -328(%rbp), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -328(%rbp)
    
    # energy component: nu * (E_A - E_B)
    movsd %xmm7, %xmm13
    subsd %xmm12, %xmm13
    mulsd %xmm6, %xmm13
    movsd -336(%rbp), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -336(%rbp)
    
.store_flux_face:
    # Store flux components to output array
    mov %r9, %rax
    imul $40, %rax               # 5 * 8
    add %r8, %rax
    
    movsd -304(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    
    jmp .next_face
    
.zero_flux_face:
    xorpd %xmm0, %xmm0
    mov %r9, %rax
    imul $40, %rax
    add %r8, %rax
    
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
    # Skip viscosity for zero flux faces? No, add it anyway per spec
    movsd -64(%rbp), %xmm0
    ucomisd .const_zero(%rip), %xmm0
    je .next_face
    
    # Apply viscosity anyway for zero-flux face
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    mov %rax, %r10
    
    mov %r9, %rax
    add $3, %rax
    mov %rax, %r11
    
    # Load A state (cell f-1)
    mov %r10, %rax
    imul $56, %rax
    movsd (%rsi,%rax), %xmm0     # rho_A
    movsd 8(%rsi,%rax), %xmm1    # u_A
    movsd 16(%rsi,%rax), %xmm2   # v_A
    movsd 24(%rsi,%rax), %xmm3   # w_A
    movsd 48(%rsi,%rax), %xmm4   # e_A
    
    # Load B state (cell f)
    mov %r11, %rax
    imul $56, %rax
    movsd 8(%rsi,%rax), %xmm5    # u_B
    movsd (%rsi,%rax), %xmm8     # rho_B
    movsd 16(%rsi,%rax), %xmm9   # v_B
    movsd 24(%rsi,%rax), %xmm10  # w_B
    movsd 48(%rsi,%rax), %xmm11  # e_B
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    jbe .nu_is_zero_2
    movsd %xmm6, %xmm7
.nu_is_zero_2:
    
    movsd -64(%rbp), %xmm6
    mulsd %xmm7, %xmm6           # nu
    
    # Compute E_A
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm7
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm7
    mulsd .const_half(%rip), %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm4, %xmm7           # E_A
    
    # Compute E_B
    movsd %xmm5, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm9, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    mulsd .const_half(%rip), %xmm12
    mulsd %xmm8, %xmm12
    addsd %xmm11, %xmm12         # E_B
    
    # Add viscous contributions
    mov %r9, %rax
    imul $40, %rax
    add %r8, %rax
    
    movsd %xmm0, %xmm13
    subsd %xmm8, %xmm13
    mulsd %xmm6, %xmm13
    movsd (%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, (%rax)
    
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm5, %xmm14
    subsd %xmm14, %xmm13
    mulsd %xmm6, %xmm13
    movsd 8(%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 8(%rax)
    
    movsd %xmm0, %xmm13
    mulsd %xmm2, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm13
    mulsd %xmm6, %xmm13
    movsd 16(%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 16(%rax)
    
    movsd %xmm0, %xmm13
    mulsd %xmm3, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    subsd %xmm14, %xmm13
    mulsd %xmm6, %xmm13
    movsd 24(%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 24(%rax)
    
    movsd %xmm7, %xmm13
    subsd %xmm12, %xmm13
    mulsd %xmm6, %xmm13
    movsd 32(%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 32(%rax)
    
.next_face:
    inc %r9
    jmp .face_loop
    
.exit:
    leave
    ret

.section .rodata
.align 8
.const_zero:    .double 0.0
.const_one:     .double 1.0
.const_half:    .double 0.5
