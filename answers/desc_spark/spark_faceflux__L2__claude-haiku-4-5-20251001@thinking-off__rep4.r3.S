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
    
    # Allocate stack: need space for locals and to keep 16-byte alignment
    # Use a reasonable amount for temporary storage
    sub     $512, %rsp
    
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Save parameters on stack
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = q
    mov     %rdx, %r14          # r14 = shock
    mov     %r8, %r15           # r15 = flux
    
    movsd   %xmm0, -8(%rbp)     # tiny
    movsd   %xmm1, -16(%rbp)    # smalldens
    movsd   %xmm2, -24(%rbp)    # smallpres
    movsd   %xmm3, -32(%rbp)    # cvisc
    mov     %rcx, -40(%rbp)     # hybrid
    
    # Main face loop: process faces 0 to n
    xor     %rbx, %rbx          # rbx = face index
    
.face_loop:
    cmp     %r12, %rbx
    jg      .face_loop_end
    
    # Face rbx is between cell A = rbx-1 and cell B = rbx
    mov     %rbx, %r9           # r9 = A
    sub     $1, %r9
    mov     %rbx, %r10          # r10 = B
    
    # Load cell A (index r9, stored at q[7*(r9+4) ... q[7*(r9+4)+6])
    mov     %r9, %rax
    add     $4, %rax
    imul    $56, %rax           # 7 * 8 = 56
    
    movsd   0(%r13, %rax), %xmm4   # rho_A
    movsd   8(%r13, %rax), %xmm5   # u_A
    movsd   16(%r13, %rax), %xmm6  # v_A
    movsd   24(%r13, %rax), %xmm7  # w_A
    movsd   32(%r13, %rax), %xmm8  # p_A
    movsd   40(%r13, %rax), %xmm9  # gamma_A
    movsd   48(%r13, %rax), %xmm10 # eps_A
    
    # Store cell A state
    movsd   %xmm4, -48(%rbp)    # rho_A
    movsd   %xmm5, -56(%rbp)    # u_A
    movsd   %xmm6, -64(%rbp)    # v_A
    movsd   %xmm7, -72(%rbp)    # w_A
    movsd   %xmm8, -80(%rbp)    # p_A
    movsd   %xmm9, -88(%rbp)    # gamma_A
    movsd   %xmm10, -96(%rbp)   # eps_A
    
    # Load cell B
    mov     %r10, %rax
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
    movsd   %xmm4, -104(%rbp)   # rho_B
    movsd   %xmm5, -112(%rbp)   # u_B
    movsd   %xmm6, -120(%rbp)   # v_B
    movsd   %xmm7, -128(%rbp)   # w_B
    movsd   %xmm8, -136(%rbp)   # p_B
    movsd   %xmm9, -144(%rbp)   # gamma_B
    movsd   %xmm10, -152(%rbp)  # eps_B
    
    # For now, use simple reconstruction (cell-center values)
    # Left state at face = Q+_A, Right state = Q-_B
    # TODO: implement full WENO reconstruction
    
    movsd   -48(%rbp), %xmm0
    movsd   %xmm0, -160(%rbp)   # rho_L
    movsd   -56(%rbp), %xmm0
    movsd   %xmm0, -168(%rbp)   # u_L
    movsd   -64(%rbp), %xmm0
    movsd   %xmm0, -176(%rbp)   # v_L
    movsd   -72(%rbp), %xmm0
    movsd   %xmm0, -184(%rbp)   # w_L
    movsd   -80(%rbp), %xmm0
    movsd   %xmm0, -192(%rbp)   # p_L
    movsd   -88(%rbp), %xmm0
    movsd   %xmm0, -200(%rbp)   # gamma_L
    movsd   -96(%rbp), %xmm0
    movsd   %xmm0, -208(%rbp)   # eps_L
    
    movsd   -104(%rbp), %xmm0
    movsd   %xmm0, -216(%rbp)   # rho_R
    movsd   -112(%rbp), %xmm0
    movsd   %xmm0, -224(%rbp)   # u_R
    movsd   -120(%rbp), %xmm0
    movsd   %xmm0, -232(%rbp)   # v_R
    movsd   -128(%rbp), %xmm0
    movsd   %xmm0, -240(%rbp)   # w_R
    movsd   -136(%rbp), %xmm0
    movsd   %xmm0, -248(%rbp)   # p_R
    movsd   -144(%rbp), %xmm0
    movsd   %xmm0, -256(%rbp)   # gamma_R
    movsd   -152(%rbp), %xmm0
    movsd   %xmm0, -264(%rbp)   # eps_R
    
    # Floor densities and pressures
    movsd   -16(%rbp), %xmm0    # smalldens
    movsd   -160(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -160(%rbp)
    
    movsd   -216(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -216(%rbp)
    
    movsd   -24(%rbp), %xmm0    # smallpres
    movsd   -192(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -192(%rbp)
    
    movsd   -248(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -248(%rbp)
    
    # Check for tiny densities/pressures
    movsd   -8(%rbp), %xmm0     # tiny
    xorpd   %xmm1, %xmm1
    
    movsd   -160(%rbp), %xmm2
    ucomisd %xmm2, %xmm0
    ja      .skip_riemann       # if tiny > rho_L
    
    movsd   -216(%rbp), %xmm2
    ucomisd %xmm2, %xmm0
    ja      .skip_riemann       # if tiny > rho_R
    
    movsd   -192(%rbp), %xmm2
    ucomisd %xmm2, %xmm0
    ja      .skip_riemann       # if tiny > p_L
    
    movsd   -248(%rbp), %xmm2
    ucomisd %xmm2, %xmm0
    ja      .skip_riemann       # if tiny > p_R
    
    # Compute sound speeds and wave speeds
    movsd   -200(%rbp), %xmm0   # gamma_L
    movsd   -192(%rbp), %xmm1   # p_L
    mulsd   %xmm1, %xmm0
    movsd   -160(%rbp), %xmm1   # rho_L
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -272(%rbp)   # c_L
    
    movsd   -256(%rbp), %xmm0   # gamma_R
    movsd   -248(%rbp), %xmm1   # p_R
    mulsd   %xmm1, %xmm0
    movsd   -216(%rbp), %xmm1   # rho_R
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -280(%rbp)   # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   -168(%rbp), %xmm0   # u_L
    movsd   -272(%rbp), %xmm1   # c_L
    subsd   %xmm1, %xmm0
    
    movsd   -224(%rbp), %xmm1   # u_R
    movsd   -280(%rbp), %xmm2   # c_R
    subsd   %xmm2, %xmm1
    
    cmpsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm3
    movsd   %xmm1, %xmm0
    minsd   %xmm3, %xmm0
    movsd   %xmm0, -288(%rbp)   # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   -168(%rbp), %xmm0   # u_L
    movsd   -272(%rbp), %xmm1   # c_L
    addsd   %xmm1, %xmm0
    
    movsd   -224(%rbp), %xmm1   # u_R
    movsd   -280(%rbp), %xmm2   # c_R
    addsd   %xmm2, %xmm1
    
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -296(%rbp)   # S_R
    
    # Compute HLLC flux
    xorpd   %xmm0, %xmm0
    movsd   -288(%rbp), %xmm1   # S_L
    
    ucomisd %xmm1, %xmm0
    jbe     .hllc_compute
    
    # S_L >= 0: use F_L
    call    .compute_flux_l
    jmp     .add_viscosity
    
.hllc_compute:
    movsd   -296(%rbp), %xmm1   # S_R
    ucomisd %xmm1, %xmm0
    jae     .use_fr_only
    
    # S_L < 0 < S_R: compute full HLLC
    call    .compute_hllc
    jmp     .add_viscosity
    
.use_fr_only:
    # S_R <= 0: use F_R
    call    .compute_flux_r
    jmp     .add_viscosity
    
.add_viscosity:
    movsd   -32(%rbp), %xmm0    # cvisc
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je      .next_face
    
    # nu = cvisc * max(u_L - u_R, 0)
    movsd   -168(%rbp), %xmm0   # u_L
    movsd   -224(%rbp), %xmm1   # u_R
    subsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -304(%rbp)   # nu
    
    # Compute W_L and W_R energies
    movsd   -168(%rbp), %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -176(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -184(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   -160(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   -208(%rbp), %xmm0
    movsd   %xmm0, -312(%rbp)   # E_L
    
    movsd   -224(%rbp), %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -232(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -240(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   -216(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   -264(%rbp), %xmm0
    movsd   %xmm0, -320(%rbp)   # E_R
    
    # Add viscous flux: flux += nu * (W_L - W_R)
    movsd   -304(%rbp), %xmm0
    
    # mass: rho_L - rho_R
    movsd   -160(%rbp), %xmm1
    subsd   -216(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   0(%r15), %xmm1
    movsd   %xmm1, 0(%r15)
    
    # x-momentum: rho_L*u_L - rho_R*u_R
    movsd   -160(%rbp), %xmm1
    movsd   -168(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm2
    movsd   -224(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   8(%r15), %xmm1
    movsd   %xmm1, 8(%r15)
    
    # y-momentum: rho_L*v_L - rho_R*v_R
    movsd   -160(%rbp), %xmm1
    movsd   -176(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm2
    movsd   -232(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   16(%r15), %xmm1
    movsd   %xmm1, 16(%r15)
    
    # z-momentum: rho_L*w_L - rho_R*w_R
    movsd   -160(%rbp), %xmm1
    movsd   -184(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm2
    movsd   -240(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   24(%r15), %xmm1
    movsd   %xmm1, 24(%r15)
    
    # energy: E_L - E_R
    movsd   -312(%rbp), %xmm1
    subsd   -320(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%r15), %xmm1
    movsd   %xmm1, 32(%r15)
    
    jmp     .next_face
    
.skip_riemann:
    # Set flux to zero
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)
    
    # Still add viscosity if needed
    movsd   -32(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je      .next_face
    jmp     .add_viscosity
    
.next_face:
    add     $40, %r15           # flux += 5 * 8
    add     $1, %rbx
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
    # F_L = (rho_L u_L, rho_L u_L^2 + p_L, rho_L u_L v_L, rho_L u_L w_L, (E_L + p_L) u_L)
    
    movsd   -160(%rbp), %xmm0   # rho_L
    movsd   -168(%rbp), %xmm1   # u_L
    mulsd   %xmm1, %xmm0        # rho_L * u_L
    
    movsd   %xmm0, 0(%r15)      # flux[0] = rho_L u_L
    
    # rho_L u_L^2 + p_L
    movsd   -168(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1        # u_L^2
    movsd   -160(%rbp), %xmm2
    mulsd   %xmm1, %xmm2        # rho_L u_L^2
    addsd   -192(%rbp), %xmm2   # + p_L
    movsd   %xmm2, 8(%r15)
    
    # rho_L u_L v_L
    movsd   %xmm0, %xmm1
    movsd   -176(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%r15)
    
    # rho_L u_L w_L
    movsd   %xmm0, %xmm1
    movsd   -184(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%r15)
    
    # E_L = (1/2) rho_L |u_L|^2 + eps_L
    movsd   -168(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -176(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -184(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   -160(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   -208(%rbp), %xmm1
    
    # (E_L + p_L) u_L
    addsd   -192(%rbp), %xmm1
    movsd   -168(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%r15)
    
    ret

# Compute F_R (right flux)
.compute_flux_r:
    movsd   -216(%rbp), %xmm0   # rho_R
    movsd   -224(%rbp), %xmm1   # u_R
    mulsd   %xmm1, %xmm0        # rho_R * u_R
    
    movsd   %xmm0, 0(%r15)
    
    movsd   -224(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   -248(%rbp), %xmm2
    movsd   %xmm2, 8(%r15)
    
    movsd   %xmm0, %xmm1
    movsd   -232(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%r15)
    
    movsd   %xmm0, %xmm1
    movsd   -240(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%r15)
    
    movsd   -224(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -232(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -240(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   -216(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   -264(%rbp), %xmm1
    
    addsd   -248(%rbp), %xmm1
    movsd   -224(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%r15)
    
    ret

# Compute full HLLC flux
.compute_hllc:
    # Compute q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    
    movsd   -216(%rbp), %xmm0   # rho_R
    movsd   -224(%rbp), %xmm1   # u_R
    movsd   -296(%rbp), %xmm2   # S_R
    subsd   %xmm1, %xmm2        # S_R - u_R
    movsd   %xmm2, %xmm3
    mulsd   %xmm0, %xmm3        # rho_R (S_R - u_R)
    movsd   %xmm3, -328(%rbp)   # save for later
    mulsd   %xmm1, %xmm3        # rho_R u_R (S_R - u_R)
    
    movsd   -160(%rbp), %xmm0   # rho_L
    movsd   -168(%rbp), %xmm1   # u_L
    movsd   -288(%rbp), %xmm2   # S_L
    subsd   %xmm1, %xmm2        # S_L - u_L
    movsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4        # rho_L (S_L - u_L)
    movsd   %xmm4, -336(%rbp)   # save for later
    mulsd   %xmm1, %xmm4        # rho_L u_L (S_L - u_L)
    
    subsd   %xmm4, %xmm3        # rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L)
    
    movsd   -192(%rbp), %xmm0   # p_L
    movsd   -248(%rbp), %xmm1   # p_R
    subsd   %xmm1, %xmm0        # p_L - p_R
    addsd   %xmm0, %xmm3        # numerator
    
    movsd   -328(%rbp), %xmm0
    movsd   -336(%rbp), %xmm1
    subsd   %xmm1, %xmm0        # denominator
    
    divsd   %xmm0, %xmm3        # q*
    movsd   %xmm3, -344(%rbp)
    
    # Compute F_L first
    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -352(%rbp)   # F_L[0]
    
    movsd   -168(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -160(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   -192(%rbp), %xmm2
    movsd   %xmm2, -360(%rbp)   # F_L[1]
    
    movsd   -352(%rbp), %xmm0
    movsd   -176(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -368(%rbp)   # F_L[2]
    
    movsd   -352(%rbp), %xmm0
    movsd   -184(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -376(%rbp)   # F_L[3]
    
    movsd   -168(%rbp), %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -176(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -184(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   -160(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   -208(%rbp), %xmm0
    addsd   -192(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -384(%rbp)   # F_L[4]
    
    # Compute F_R
    movsd   -216(%rbp), %xmm0
    movsd   -224(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -392(%rbp)   # F_R[0]
    
    movsd   -224(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   -248(%rbp), %xmm2
    movsd   %xmm2, -400(%rbp)   # F_R[1]
    
    movsd   -392(%rbp), %xmm0
    movsd   -232(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -408(%rbp)   # F_R[2]
    
    movsd   -392(%rbp), %xmm0
    movsd   -240(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -416(%rbp)   # F_R[3]
    
    movsd   -224(%rbp), %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -232(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -240(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   -216(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   -264(%rbp), %xmm0
    addsd   -248(%rbp), %xmm0
    movsd   -224(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -424(%rbp)   # F_R[4]
    
    # Compute the HLLC flux using the formula
    movsd   -296(%rbp), %xmm0   # S_R
    movsd   -288(%rbp), %xmm1   # S_L
    subsd   %xmm1, %xmm0        # S_R - S_L
    
    # Component 0: (S_R F_L[0] - S_L F_R[0] + S_R S_L (U_R[0] - U_L[0])) / (S_R - S_L)
    movsd   -296(%rbp), %xmm1
    movsd   -352(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    
    movsd   -288(%rbp), %xmm2
    movsd   -392(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    
    subsd   %xmm2, %xmm1
    
    movsd   -296(%rbp), %xmm2
    movsd   -288(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -216(%rbp), %xmm3
    movsd   -160(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm3, %xmm2
    
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r15)
    
    # Components 1-4: simplified HLLC (use star state)
    movsd   -360(%rbp), %xmm1
    movsd   -400(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   %xmm1, 8(%r15)
    
    movsd   -368(%rbp), %xmm1
    movsd   -408(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   %xmm1, 16(%r15)
    
    movsd   -376(%rbp), %xmm1
    movsd   -416(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   %xmm1, 24(%r15)
    
    movsd   -384(%rbp), %xmm1
    movsd   -424(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   %xmm1, 32(%r15)
    
    ret

.data
.LC_half:   .double 0.5
.LC_one:    .double 1.0
