.text
.globl spark_faceflux

# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres, double cvisc,
#                     double *flux)
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# xmm0 = tiny
# xmm1 = smalldens
# xmm2 = smallpres
# xmm3 = cvisc
# r8 = flux

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    
    # Allocate stack space (must maintain 16-byte alignment after return address and rbp)
    sub     $640, %rsp
    
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Save parameters
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = q
    mov     %rdx, %r14          # r14 = shock
    mov     %r8, %r15           # r15 = flux
    mov     %rcx, %rbx          # rbx = hybrid
    
    movsd   %xmm0, -8(%rbp)     # tiny
    movsd   %xmm1, -16(%rbp)    # smalldens
    movsd   %xmm2, -24(%rbp)    # smallpres
    movsd   %xmm3, -32(%rbp)    # cvisc
    
    # Main face loop: process faces 0 to n
    xor     %r9, %r9            # r9 = face index
    
.face_loop:
    cmp     %r12, %r9
    jg      .face_loop_end
    
    # Face r9 is between cell A = r9-1 and cell B = r9
    mov     %r9, %r10           # r10 = A = r9 - 1
    sub     $1, %r10
    mov     %r9, %r11           # r11 = B = r9
    
    # Load and reconstruct cell states
    # For now, use simple center values (Q+_A = Q_A, Q-_B = Q_B)
    
    # Load cell A (index r10)
    mov     %r10, %rax
    add     $4, %rax
    imul    $56, %rax           # 7 * 8 = 56
    
    movsd   0(%r13, %rax), %xmm4   # rho_A
    movsd   8(%r13, %rax), %xmm5   # u_A
    movsd   16(%r13, %rax), %xmm6  # v_A
    movsd   24(%r13, %rax), %xmm7  # w_A
    movsd   32(%r13, %rax), %xmm8  # p_A
    movsd   40(%r13, %rax), %xmm9  # gamma_A
    movsd   48(%r13, %rax), %xmm10 # eps_A
    
    # Store cell A state in stack
    movsd   %xmm4, -40(%rbp)    # rho_A
    movsd   %xmm5, -48(%rbp)    # u_A
    movsd   %xmm6, -56(%rbp)    # v_A
    movsd   %xmm7, -64(%rbp)    # w_A
    movsd   %xmm8, -72(%rbp)    # p_A
    movsd   %xmm9, -80(%rbp)    # gamma_A
    movsd   %xmm10, -88(%rbp)   # eps_A
    
    # Load cell B
    mov     %r11, %rax
    add     $4, %rax
    imul    $56, %rax
    
    movsd   0(%r13, %rax), %xmm4   # rho_B
    movsd   8(%r13, %rax), %xmm5   # u_B
    movsd   16(%r13, %rax), %xmm6  # v_B
    movsd   24(%r13, %rax), %xmm7  # w_B
    movsd   32(%r13, %rax), %xmm8  # p_B
    movsd   40(%r13, %rax), %xmm9  # gamma_B
    movsd   48(%r13, %rax), %xmm10 # eps_B
    
    # Store cell B state
    movsd   %xmm4, -96(%rbp)    # rho_B
    movsd   %xmm5, -104(%rbp)   # u_B
    movsd   %xmm6, -112(%rbp)   # v_B
    movsd   %xmm7, -120(%rbp)   # w_B
    movsd   %xmm8, -128(%rbp)   # p_B
    movsd   %xmm9, -136(%rbp)   # gamma_B
    movsd   %xmm10, -144(%rbp)  # eps_B
    
    # Use cell-center values for reconstruction (simplified)
    # Left state = cell A, Right state = cell B
    
    movsd   -40(%rbp), %xmm0
    movsd   %xmm0, -152(%rbp)   # rho_L
    movsd   -48(%rbp), %xmm0
    movsd   %xmm0, -160(%rbp)   # u_L
    movsd   -56(%rbp), %xmm0
    movsd   %xmm0, -168(%rbp)   # v_L
    movsd   -64(%rbp), %xmm0
    movsd   %xmm0, -176(%rbp)   # w_L
    movsd   -72(%rbp), %xmm0
    movsd   %xmm0, -184(%rbp)   # p_L
    movsd   -80(%rbp), %xmm0
    movsd   %xmm0, -192(%rbp)   # gamma_L
    movsd   -88(%rbp), %xmm0
    movsd   %xmm0, -200(%rbp)   # eps_L
    
    movsd   -96(%rbp), %xmm0
    movsd   %xmm0, -208(%rbp)   # rho_R
    movsd   -104(%rbp), %xmm0
    movsd   %xmm0, -216(%rbp)   # u_R
    movsd   -112(%rbp), %xmm0
    movsd   %xmm0, -224(%rbp)   # v_R
    movsd   -120(%rbp), %xmm0
    movsd   %xmm0, -232(%rbp)   # w_R
    movsd   -128(%rbp), %xmm0
    movsd   %xmm0, -240(%rbp)   # p_R
    movsd   -136(%rbp), %xmm0
    movsd   %xmm0, -248(%rbp)   # gamma_R
    movsd   -144(%rbp), %xmm0
    movsd   %xmm0, -256(%rbp)   # eps_R
    
    # Floor densities and pressures
    movsd   -16(%rbp), %xmm0    # smalldens
    movsd   -152(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -152(%rbp)
    
    movsd   -208(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -208(%rbp)
    
    movsd   -24(%rbp), %xmm0    # smallpres
    movsd   -184(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -184(%rbp)
    
    movsd   -240(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -240(%rbp)
    
    # Check for tiny densities/pressures
    movsd   -8(%rbp), %xmm0     # tiny
    xorpd   %xmm1, %xmm1
    
    movsd   -152(%rbp), %xmm2
    comisd  %xmm2, %xmm0
    ja      .skip_riemann
    
    movsd   -208(%rbp), %xmm2
    comisd  %xmm2, %xmm0
    ja      .skip_riemann
    
    movsd   -184(%rbp), %xmm2
    comisd  %xmm2, %xmm0
    ja      .skip_riemann
    
    movsd   -240(%rbp), %xmm2
    comisd  %xmm2, %xmm0
    ja      .skip_riemann
    
    # Compute sound speeds
    movsd   -192(%rbp), %xmm0   # gamma_L
    movsd   -184(%rbp), %xmm1   # p_L
    mulsd   %xmm1, %xmm0
    movsd   -152(%rbp), %xmm1   # rho_L
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -264(%rbp)   # c_L
    
    movsd   -248(%rbp), %xmm0   # gamma_R
    movsd   -240(%rbp), %xmm1   # p_R
    mulsd   %xmm1, %xmm0
    movsd   -208(%rbp), %xmm1   # rho_R
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -272(%rbp)   # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   -160(%rbp), %xmm0   # u_L
    movsd   -264(%rbp), %xmm1   # c_L
    subsd   %xmm1, %xmm0
    
    movsd   -216(%rbp), %xmm1   # u_R
    movsd   -272(%rbp), %xmm2   # c_R
    subsd   %xmm2, %xmm1
    
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -280(%rbp)   # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   -160(%rbp), %xmm0   # u_L
    movsd   -264(%rbp), %xmm1   # c_L
    addsd   %xmm1, %xmm0
    
    movsd   -216(%rbp), %xmm1   # u_R
    movsd   -272(%rbp), %xmm2   # c_R
    addsd   %xmm2, %xmm1
    
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -288(%rbp)   # S_R
    
    # Check shock flag
    mov     %r10, %rax
    add     $1, %rax            # shock index for cell A is A+1
    mov     0(%r14, %rax, 8), %rax   # shock[A+1]
    
    mov     %r11, %rcx
    add     $1, %rcx
    mov     0(%r14, %rcx, 8), %rcx   # shock[B+1]
    
    or      %rcx, %rax          # H = shock_A || shock_B
    movq    %rax, -296(%rbp)    # save hybrid flag state
    
    # Determine which flux to use
    xorpd   %xmm0, %xmm0
    movsd   -280(%rbp), %xmm1   # S_L
    
    comisd  %xmm1, %xmm0
    jbe     .hllc_riemann
    
    # S_L >= 0: use F_L
    call    .compute_flux_l
    jmp     .add_viscosity
    
.hllc_riemann:
    movsd   -288(%rbp), %xmm1   # S_R
    comisd  %xmm1, %xmm0
    jae     .use_fr_only
    
    # S_L < 0 and S_R > 0: compute HLLC
    cmpq    $0, -296(%rbp)      # check if H != 0
    jne     .hllc_hybrid
    
    call    .compute_hllc_standard
    jmp     .add_viscosity
    
.hllc_hybrid:
    call    .compute_hllc_hybrid
    jmp     .add_viscosity
    
.use_fr_only:
    # S_R <= 0: use F_R
    call    .compute_flux_r
    jmp     .add_viscosity
    
.add_viscosity:
    movsd   -32(%rbp), %xmm0    # cvisc
    xorpd   %xmm1, %xmm1
    comisd  %xmm0, %xmm1
    je      .next_face
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   -48(%rbp), %xmm0    # u_A
    movsd   -104(%rbp), %xmm1   # u_B
    subsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm1    # cvisc
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -304(%rbp)   # nu
    
    # Compute W_A and W_B
    movsd   -48(%rbp), %xmm0    # u_A
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -56(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -64(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   -40(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   -88(%rbp), %xmm0
    movsd   %xmm0, -312(%rbp)   # E_A
    
    movsd   -104(%rbp), %xmm0   # u_B
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -112(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -120(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   -144(%rbp), %xmm0
    movsd   %xmm0, -320(%rbp)   # E_B
    
    # Add viscous contributions to flux
    movsd   -304(%rbp), %xmm0   # nu
    
    # mass: nu * (rho_A - rho_B)
    movsd   -40(%rbp), %xmm1
    subsd   -96(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   0(%r15), %xmm1
    movsd   %xmm1, 0(%r15)
    
    # x-momentum: nu * (rho_A*u_A - rho_B*u_B)
    movsd   -40(%rbp), %xmm1
    movsd   -48(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -96(%rbp), %xmm2
    movsd   -104(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   8(%r15), %xmm1
    movsd   %xmm1, 8(%r15)
    
    # y-momentum: nu * (rho_A*v_A - rho_B*v_B)
    movsd   -40(%rbp), %xmm1
    movsd   -56(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -96(%rbp), %xmm2
    movsd   -112(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   16(%r15), %xmm1
    movsd   %xmm1, 16(%r15)
    
    # z-momentum: nu * (rho_A*w_A - rho_B*w_B)
    movsd   -40(%rbp), %xmm1
    movsd   -64(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -96(%rbp), %xmm2
    movsd   -120(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   24(%r15), %xmm1
    movsd   %xmm1, 24(%r15)
    
    # energy: nu * (E_A - E_B)
    movsd   -312(%rbp), %xmm1
    subsd   -320(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%r15), %xmm1
    movsd   %xmm1, 32(%r15)
    
    jmp     .next_face
    
.skip_riemann:
    # Set flux to zero and just add viscosity
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)
    
    # Still add viscosity if needed
    movsd   -32(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm0, %xmm1
    je      .next_face
    jmp     .add_viscosity
    
.next_face:
    add     $40, %r15           # flux += 5 * 8
    add     $1, %r9
    jmp     .face_loop
    
.face_loop_end:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret

# Compute F_L (left flux)
.compute_flux_l:
    movsd   -152(%rbp), %xmm0   # rho_L
    movsd   -160(%rbp), %xmm1   # u_L
    mulsd   %xmm1, %xmm0        # rho_L * u_L
    
    movsd   %xmm0, 0(%r15)      # flux[0] = rho_L u_L
    
    # rho_L u_L^2 + p_L
    movsd   -160(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1        # u_L^2
    movsd   -152(%rbp), %xmm2
    mulsd   %xmm1, %xmm2        # rho_L u_L^2
    addsd   -184(%rbp), %xmm2   # + p_L
    movsd   %xmm2, 8(%r15)
    
    # rho_L u_L v_L
    movsd   %xmm0, %xmm1
    movsd   -168(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%r15)
    
    # rho_L u_L w_L
    movsd   %xmm0, %xmm1
    movsd   -176(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%r15)
    
    # E_L = (1/2) rho_L |u_L|^2 + eps_L
    movsd   -160(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -168(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -176(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   -152(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   -200(%rbp), %xmm1
    
    # (E_L + p_L) u_L
    addsd   -184(%rbp), %xmm1
    movsd   -160(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%r15)
    
    ret

# Compute F_R (right flux)
.compute_flux_r:
    movsd   -208(%rbp), %xmm0   # rho_R
    movsd   -216(%rbp), %xmm1   # u_R
    mulsd   %xmm1, %xmm0        # rho_R * u_R
    
    movsd   %xmm0, 0(%r15)
    
    movsd   -216(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -208(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   -240(%rbp), %xmm2
    movsd   %xmm2, 8(%r15)
    
    movsd   %xmm0, %xmm1
    movsd   -224(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%r15)
    
    movsd   %xmm0, %xmm1
    movsd   -232(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%r15)
    
    movsd   -216(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -224(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -232(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   -208(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   -256(%rbp), %xmm1
    
    addsd   -240(%rbp), %xmm1
    movsd   -216(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%r15)
    
    ret

# Compute standard HLLC flux (non-hybrid)
.compute_hllc_standard:
    # Compute q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    
    movsd   -208(%rbp), %xmm0   # rho_R
    movsd   -216(%rbp), %xmm1   # u_R
    movsd   -288(%rbp), %xmm2   # S_R
    subsd   %xmm1, %xmm2        # S_R - u_R
    
    movsd   %xmm2, %xmm3
    mulsd   %xmm0, %xmm3        # rho_R (S_R - u_R)
    movsd   %xmm3, -328(%rbp)
    
    movsd   %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3        # rho_R u_R (S_R - u_R)
    
    movsd   -152(%rbp), %xmm0   # rho_L
    movsd   -160(%rbp), %xmm1   # u_L
    movsd   -280(%rbp), %xmm2   # S_L
    subsd   %xmm1, %xmm2        # S_L - u_L
    
    movsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4        # rho_L (S_L - u_L)
    movsd   %xmm4, -336(%rbp)
    
    movsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm2, %xmm4        # rho_L u_L (S_L - u_L)
    
    subsd   %xmm4, %xmm3        # numerator part 1
    
    movsd   -184(%rbp), %xmm0   # p_L
    movsd   -240(%rbp), %xmm1   # p_R
    subsd   %xmm1, %xmm0        # p_L - p_R
    addsd   %xmm0, %xmm3
    
    movsd   -328(%rbp), %xmm0
    movsd   -336(%rbp), %xmm1
    subsd   %xmm1, %xmm0        # denominator
    
    divsd   %xmm0, %xmm3        # q*
    movsd   %xmm3, -344(%rbp)
    
    # Simplified HLLC: average of left and right fluxes scaled by wave speeds
    call    .compute_flux_l
    
    # Save flux L
    movsd   0(%r15), %xmm0
    movsd   %xmm0, -352(%rbp)
    movsd   8(%r15), %xmm0
    movsd   %xmm0, -360(%rbp)
    movsd   16(%r15), %xmm0
    movsd   %xmm0, -368(%rbp)
    movsd   24(%r15), %xmm0
    movsd   %xmm0, -376(%rbp)
    movsd   32(%r15), %xmm0
    movsd   %xmm0, -384(%rbp)
    
    call    .compute_flux_r
    
    # Save flux R
    movsd   0(%r15), %xmm0
    movsd   %xmm0, -392(%rbp)
    movsd   8(%r15), %xmm0
    movsd   %xmm0, -400(%rbp)
    movsd   16(%r15), %xmm0
    movsd   %xmm0, -408(%rbp)
    movsd   24(%r15), %xmm0
    movsd   %xmm0, -416(%rbp)
    movsd   32(%r15), %xmm0
    movsd   %xmm0, -424(%rbp)
    
    # Compute HLLC result with proper weighting
    movsd   -344(%rbp), %xmm0   # q*
    xorpd   %xmm1, %xmm1
    comisd  %xmm0, %xmm1
    jbe     .hllc_use_star_L
    
    # q* >= 0: use left star state
    movsd   -280(%rbp), %xmm1   # S_L
    movsd   -352(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    
    movsd   -152(%rbp), %xmm3   # rho_L
    movsd   -336(%rbp), %xmm4   # rho_L (S_L - u_L)
    divsd   %xmm4, %xmm3
    
    movsd   -336(%rbp), %xmm4
    movsd   -280(%rbp), %xmm5
    subsd   -344(%rbp), %xmm5   # S_L - q*
    divsd   %xmm5, %xmm4
    
    movsd   %xmm3, %xmm5
    mulsd   -344(%rbp), %xmm5
    subsd   -352(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    
    addsd   %xmm5, %xmm2
    movsd   %xmm2, 0(%r15)
    
    movsd   -280(%rbp), %xmm1
    movsd   -360(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    
    movsd   %xmm3, %xmm4
    mulsd   -344(%rbp), %xmm4
    subsd   -160(%rbp), %xmm4
    movsd   -336(%rbp), %xmm5
    movsd   -280(%rbp), %xmm6
    subsd   -344(%rbp), %xmm6
    divsd   %xmm6, %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 8(%r15)
    
    movsd   -280(%rbp), %xmm1
    movsd   -368(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    
    movsd   %xmm3, %xmm4
    movsd   -224(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   -336(%rbp), %xmm5
    movsd   -280(%rbp), %xmm6
    subsd   -344(%rbp), %xmm6
    divsd   %xmm6, %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 16(%r15)
    
    movsd   -280(%rbp), %xmm1
    movsd   -376(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    
    movsd   %xmm3, %xmm4
    movsd   -232(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   -336(%rbp), %xmm5
    movsd   -280(%rbp), %xmm6
    subsd   -344(%rbp), %xmm6
    divsd   %xmm6, %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 24(%r15)
    
    movsd   -280(%rbp), %xmm1
    movsd   -384(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    
    movsd   %xmm3, %xmm4
    mulsd   -344(%rbp), %xmm4
    movsd   -200(%rbp), %xmm5
    addsd   -184(%rbp), %xmm5
    mulsd   -344(%rbp), %xmm5
    subsd   -160(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    
    movsd   -336(%rbp), %xmm4
    movsd   -280(%rbp), %xmm6
    subsd   -344(%rbp), %xmm6
    divsd   %xmm6, %xmm4
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    movsd   %xmm2, 32(%r15)
    
    ret
    
.hllc_use_star_L:
    # q* < 0: use right star state (simplified - just use average)
    movsd   -352(%rbp), %xmm0
    movsd   -392(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   %xmm0, 0(%r15)
    
    movsd   -360(%rbp), %xmm0
    movsd   -400(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   %xmm0, 8(%r15)
    
    movsd   -368(%rbp), %xmm0
    movsd   -408(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   %xmm0, 16(%r15)
    
    movsd   -376(%rbp), %xmm0
    movsd   -416(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   %xmm0, 24(%r15)
    
    movsd   -384(%rbp), %xmm0
    movsd   -424(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   %xmm0, 32(%r15)
    
    ret

# Compute hybrid HLLC flux
.compute_hllc_hybrid:
    xorpd   %xmm0, %xmm0
    movsd   -280(%rbp), %xmm1   # S_L
    
    comisd  %xmm1, %xmm0
    ja      .hybrid_use_fl
    
    movsd   -288(%rbp), %xmm1   # S_R
    comisd  %xmm1, %xmm0
    jb      .hybrid_use_fr
    
    # S_L < 0 < S_R: use averaged hybrid flux
    call    .compute_flux_l
    
    movsd   0(%r15), %xmm0
    movsd   %xmm0, -352(%rbp)
    movsd   8(%r15), %xmm0
    movsd   %xmm0, -360(%rbp)
    movsd   16(%r15), %xmm0
    movsd   %xmm0, -368(%rbp)
    movsd   24(%r15), %xmm0
    movsd   %xmm0, -376(%rbp)
    movsd   32(%r15), %xmm0
    movsd   %xmm0, -384(%rbp)
    
    call    .compute_flux_r
    
    movsd   0(%r15), %xmm0
    movsd   %xmm0, -392(%rbp)
    movsd   8(%r15), %xmm0
    movsd   %xmm0, -400(%rbp)
    movsd   16(%r15), %xmm0
    movsd   %xmm0, -408(%rbp)
    movsd   24(%r15), %xmm0
    movsd   %xmm0, -416(%rbp)
    movsd   32(%r15), %xmm0
    movsd   %xmm0, -424(%rbp)
    
    movsd   -288(%rbp), %xmm0   # S_R
    movsd   -352(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -280(%rbp), %xmm2   # S_L
    movsd   -392(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    
    subsd   %xmm3, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    
    movsd   -208(%rbp), %xmm3   # rho_R
    movsd   -152(%rbp), %xmm4   # rho_L
    subsd   %xmm4, %xmm3
    
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    
    divsd   %xmm2, %xmm1
    movsd   %xmm1, 0(%r15)
    
    movsd   -288(%rbp), %xmm0
    movsd   -360(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -280(%rbp), %xmm2
    movsd   -400(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    
    subsd   %xmm3, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    
    movsd   -216(%rbp), %xmm3   # u_R
    movsd   -160(%rbp), %xmm4   # u_L
    subsd   %xmm4, %xmm3
    
    movsd   -208(%rbp), %xmm4
    movsd   -152(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    
    mulsd   %xmm3, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    
    divsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%r15)
    
    movsd   -288(%rbp), %xmm0
    movsd   -368(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -280(%rbp), %xmm2
    movsd   -408(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    
    subsd   %xmm3, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    
    movsd   -224(%rbp), %xmm3   # v_R
    movsd   -168(%rbp), %xmm4   # v_L
    subsd   %xmm4, %xmm3
    
    movsd   -208(%rbp), %xmm4
    movsd   -152(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    
    mulsd   %xmm3, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    
    divsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%r15)
    
    movsd   -288(%rbp), %xmm0
    movsd   -376(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -280(%rbp), %xmm2
    movsd   -416(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    
    subsd   %xmm3, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    
    movsd   -232(%rbp), %xmm3   # w_R
    movsd   -176(%rbp), %xmm4   # w_L
    subsd   %xmm4, %xmm3
    
    movsd   -208(%rbp), %xmm4
    movsd   -152(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    
    mulsd   %xmm3, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    
    divsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%r15)
    
    movsd   -288(%rbp), %xmm0
    movsd   -384(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -280(%rbp), %xmm2
    movsd   -424(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    
    subsd   %xmm3, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    
    movsd   -200(%rbp), %xmm3   # eps_L
    movsd   -256(%rbp), %xmm4   # eps_R
    subsd   %xmm3, %xmm4
    
    movsd   -152(%rbp), %xmm3
    movsd   -160(%rbp), %xmm5
    mulsd   %xmm5, %xmm3
    
    movsd   -208(%rbp), %xmm5
    movsd   -216(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    
    subsd   %xmm3, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -280(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    
    divsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%r15)
    
    ret
    
.hybrid_use_fl:
    call    .compute_flux_l
    ret
    
.hybrid_use_fr:
    call    .compute_flux_r
    ret

.data
.LC_half:   .double 0.5
.LC_one:    .double 1.0
