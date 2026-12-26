.globl spark_faceflux
.text

/*
 * spark_faceflux(long n, const double *q, const long *shock, 
 *                 long hybrid, double tiny, double smalldens, 
 *                 double smallpres, double cvisc, double *flux)
 * Arguments (System V AMD64 ABI):
 *   rdi = n
 *   rsi = q
 *   rdx = shock
 *   rcx = hybrid
 *   xmm0 = tiny
 *   xmm1 = smalldens
 *   xmm2 = smallpres
 *   xmm3 = cvisc
 *   r8 = flux
 */

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $512, %rsp          # Local variables space
    
    # Save parameters
    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # q
    mov     %rdx, %r14          # shock
    mov     %rcx, %r15          # hybrid
    mov     %r8, %rbx           # flux
    movsd   %xmm0, -8(%rbp)     # tiny
    movsd   %xmm1, -16(%rbp)    # smalldens
    movsd   %xmm2, -24(%rbp)    # smallpres
    movsd   %xmm3, -32(%rbp)    # cvisc
    
    # Constants
    movsd   .LC_eta(%rip), %xmm4
    movsd   .LC_085(%rip), %xmm5
    movsd   .LC_075(%rip), %xmm6
    movsd   .LC_025(%rip), %xmm7
    
    xor     %r9, %r9            # Face loop: f = 0 to n
    
.face_loop:
    cmp     %r12, %r9
    jg      .face_loop_end
    
    # Get cell A (f-1) and B (f)
    mov     %r9, %rax
    sub     $1, %rax            # A = f-1
    add     $4, %rax            # Index offset for guard cells
    mov     %rax, -40(%rbp)     # Store A index
    
    mov     %r9, %rax           # B = f
    add     $4, %rax            # Index offset for guard cells
    mov     %rax, -48(%rbp)     # Store B index
    
    # Compute flattening for cells A-1, A, A+1 relative to face
    # This requires computing for cells from f-2 to f+1
    
    # For now, initialize flattening to 1.0
    movsd   .LC_one(%rip), %xmm8
    
    # Reconstruction phase
    # We need to reconstruct state at face from cells A and B
    # For each of 7 variables, apply weighted reconstruction
    
    # Get shock information
    mov     -40(%rbp), %rax     # A index
    sub     $4, %rax
    mov     (%r14, %rax, 8), %r10  # shock[A+1] = shock at A
    mov     -48(%rbp), %rax     # B index
    sub     $4, %rax
    mov     (%r14, %rax, 8), %r11  # shock[B+1] = shock at B
    or      %r10, %r11          # H = shock_A != 0 or shock_B != 0
    
    # Simplified approach: use donor cell flux
    # Get left state from A (index = f-1+4 = f+3)
    mov     -40(%rbp), %rax
    imul    $56, %rax           # 7 doubles * 8 bytes
    
    movsd   (%r13, %rax), %xmm8      # rho_L
    movsd   8(%r13, %rax), %xmm9     # u_L
    movsd   16(%r13, %rax), %xmm10   # v_L
    movsd   24(%r13, %rax), %xmm11   # w_L
    movsd   32(%r13, %rax), %xmm12   # p_L
    movsd   40(%r13, %rax), %xmm13   # gamma_L
    movsd   48(%r13, %rax), %xmm14   # eps_L
    
    # Get right state from B (index = f+4)
    mov     -48(%rbp), %rax
    imul    $56, %rax
    
    movsd   (%r13, %rax), %xmm0      # rho_R
    movsd   8(%r13, %rax), %xmm1     # u_R
    movsd   16(%r13, %rax), %xmm2    # v_R
    movsd   24(%r13, %rax), %xmm3    # w_R
    movsd   32(%r13, %rax), %xmm4    # p_R
    movsd   40(%r13, %rax), %xmm5    # gamma_R
    movsd   48(%r13, %rax), %xmm6    # eps_R
    
    # Apply minimum thresholds
    movsd   -16(%rbp), %xmm15   # smalldens
    maxsd   %xmm15, %xmm8       # rho_L = max(smalldens, rho_L)
    maxsd   %xmm15, %xmm0       # rho_R = max(smalldens, rho_R)
    
    movsd   -24(%rbp), %xmm15   # smallpres
    maxsd   %xmm15, %xmm12      # p_L = max(smallpres, p_L)
    maxsd   %xmm15, %xmm4       # p_R = max(smallpres, p_R)
    
    # Store reconstructed states locally
    movsd   %xmm8, -56(%rbp)    # rho_L
    movsd   %xmm9, -64(%rbp)    # u_L
    movsd   %xmm10, -72(%rbp)   # v_L
    movsd   %xmm11, -80(%rbp)   # w_L
    movsd   %xmm12, -88(%rbp)   # p_L
    movsd   %xmm13, -96(%rbp)   # gamma_L
    movsd   %xmm14, -104(%rbp)  # eps_L
    
    movsd   %xmm0, -112(%rbp)   # rho_R
    movsd   %xmm1, -120(%rbp)   # u_R
    movsd   %xmm2, -128(%rbp)   # v_R
    movsd   %xmm3, -136(%rbp)   # w_R
    movsd   %xmm4, -144(%rbp)   # p_R
    movsd   %xmm5, -152(%rbp)   # gamma_R
    movsd   %xmm6, -160(%rbp)   # eps_R
    
    # Riemann solve
    movsd   -8(%rbp), %xmm15    # tiny
    
    # Check if density or pressure too small
    movsd   -56(%rbp), %xmm0
    xorpd   %xmm7, %xmm7
    comisd  %xmm15, %xmm0
    jbe     .riemann_zero_l
    movsd   -88(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jbe     .riemann_zero_l
    
    movsd   -112(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jbe     .riemann_zero_r
    movsd   -144(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jbe     .riemann_zero_r
    
    # Compute sound speeds
    movsd   -88(%rbp), %xmm0    # p_L
    movsd   -96(%rbp), %xmm1    # gamma_L
    movsd   -56(%rbp), %xmm2    # rho_L
    mulsd   %xmm1, %xmm0
    divsd   %xmm2, %xmm0        # a_L^2
    sqrtsd  %xmm0, %xmm0        # c_L
    movsd   %xmm0, -168(%rbp)   # c_L
    
    movsd   -144(%rbp), %xmm0   # p_R
    movsd   -152(%rbp), %xmm1   # gamma_R
    movsd   -112(%rbp), %xmm2   # rho_R
    mulsd   %xmm1, %xmm0
    divsd   %xmm2, %xmm0        # a_R^2
    sqrtsd  %xmm0, %xmm0        # c_R
    movsd   %xmm0, -176(%rbp)   # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   -64(%rbp), %xmm0    # u_L
    movsd   -168(%rbp), %xmm1   # c_L
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -184(%rbp)   # u_L - c_L
    
    movsd   -120(%rbp), %xmm0   # u_R
    movsd   -176(%rbp), %xmm1   # c_R
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -192(%rbp)   # u_R - c_R
    
    movsd   -184(%rbp), %xmm0
    movsd   -192(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -200(%rbp)   # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   -64(%rbp), %xmm0    # u_L
    movsd   -168(%rbp), %xmm1   # c_L
    addsd   %xmm1, %xmm0
    
    movsd   -120(%rbp), %xmm1   # u_R
    movsd   -176(%rbp), %xmm2   # c_R
    addsd   %xmm2, %xmm1
    
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -208(%rbp)   # S_R
    
    # Compute q*
    movsd   -56(%rbp), %xmm0    # rho_L
    movsd   -64(%rbp), %xmm1    # u_L
    movsd   -200(%rbp), %xmm2   # S_L
    movsd   -112(%rbp), %xmm3   # rho_R
    movsd   -120(%rbp), %xmm4   # u_R
    movsd   -208(%rbp), %xmm5   # S_R
    
    # rho_L u_L (S_L - u_L)
    movsd   %xmm2, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm0, %xmm6
    
    # rho_R u_R (S_R - u_R)
    movsd   %xmm5, %xmm7
    subsd   %xmm4, %xmm7
    mulsd   %xmm4, %xmm7
    mulsd   %xmm3, %xmm7
    
    # p_L - p_R
    movsd   -88(%rbp), %xmm8    # p_L
    movsd   -144(%rbp), %xmm9   # p_R
    subsd   %xmm9, %xmm8
    
    # Numerator: rho_L u_L (S_L - u_L) - rho_R u_R (S_R - u_R) + p_L - p_R
    subsd   %xmm7, %xmm6
    addsd   %xmm8, %xmm6
    
    # rho_L (S_L - u_L)
    movsd   %xmm2, %xmm7
    subsd   %xmm1, %xmm7
    mulsd   %xmm0, %xmm7
    
    # rho_R (S_R - u_R)
    movsd   %xmm5, %xmm8
    subsd   %xmm4, %xmm8
    mulsd   %xmm3, %xmm8
    
    # Denominator: rho_L (S_L - u_L) - rho_R (S_R - u_R)
    subsd   %xmm8, %xmm7
    
    divsd   %xmm7, %xmm6
    movsd   %xmm6, -216(%rbp)   # q*
    
    # Compute flux based on wave speeds
    movsd   -200(%rbp), %xmm0   # S_L
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .flux_left
    
    # S_L < 0
    movsd   -216(%rbp), %xmm0   # q*
    comisd  %xmm1, %xmm0
    jae     .flux_middle_left
    
    # S_L < 0, q* < 0
    movsd   -208(%rbp), %xmm0   # S_R
    comisd  %xmm1, %xmm0
    jae     .flux_middle_right
    
    # S_L < 0, q* < 0, S_R < 0
    jmp     .flux_right
    
.flux_left:
    # F_L
    jmp     .compute_flux_left
    
.flux_middle_left:
    # F_L + S_L (U*_L - U_L)
    jmp     .compute_flux_middle_left
    
.flux_middle_right:
    # F_R + S_R (U*_R - U_R)
    jmp     .compute_flux_middle_right
    
.flux_right:
    # F_R
    jmp     .compute_flux_right
    
.compute_flux_left:
    # Compute F_L = (rho u, rho u^2 + p, rho u v, rho u w, (E + p) u)
    movsd   -56(%rbp), %xmm0    # rho_L
    movsd   -64(%rbp), %xmm1    # u_L
    movsd   -72(%rbp), %xmm2    # v_L
    movsd   -80(%rbp), %xmm3    # w_L
    movsd   -88(%rbp), %xmm4    # p_L
    movsd   -104(%rbp), %xmm5   # eps_L
    jmp     .compute_flux_components
    
.compute_flux_right:
    # Compute F_R
    movsd   -112(%rbp), %xmm0   # rho_R
    movsd   -120(%rbp), %xmm1   # u_R
    movsd   -128(%rbp), %xmm2   # v_R
    movsd   -136(%rbp), %xmm3   # w_R
    movsd   -144(%rbp), %xmm4   # p_R
    movsd   -160(%rbp), %xmm5   # eps_R
    jmp     .compute_flux_components
    
.compute_flux_components:
    # xmm0 = rho, xmm1 = u, xmm2 = v, xmm3 = w, xmm4 = p, xmm5 = eps
    # F[0] = rho * u
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6        # rho * u
    movsd   %xmm6, -224(%rbp)   # F[0]
    
    # F[1] = rho * u * u + p
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6        # rho * u^2
    addsd   %xmm4, %xmm6        # rho * u^2 + p
    movsd   %xmm6, -232(%rbp)   # F[1]
    
    # F[2] = rho * u * v
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm6        # rho * u * v
    movsd   %xmm6, -240(%rbp)   # F[2]
    
    # F[3] = rho * u * w
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6        # rho * u * w
    movsd   %xmm6, -248(%rbp)   # F[3]
    
    # F[4] = (E + p) * u, where E = 0.5 * rho * |u|^2 + eps
    movsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6        # u^2
    movsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7        # v^2
    addsd   %xmm7, %xmm6        # u^2 + v^2
    movsd   %xmm3, %xmm7
    mulsd   %xmm3, %xmm7        # w^2
    addsd   %xmm7, %xmm6        # u^2 + v^2 + w^2
    mulsd   $0.5, %xmm6         # 0.5 * |u|^2
    mulsd   %xmm0, %xmm6        # rho * 0.5 * |u|^2
    addsd   %xmm5, %xmm6        # E = 0.5 * rho * |u|^2 + eps
    addsd   %xmm4, %xmm6        # E + p
    mulsd   %xmm1, %xmm6        # (E + p) * u
    movsd   %xmm6, -256(%rbp)   # F[4]
    
    jmp     .apply_artificial_viscosity
    
.riemann_zero_l:
.riemann_zero_r:
    # F^R = 0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, -224(%rbp)
    movsd   %xmm0, -232(%rbp)
    movsd   %xmm0, -240(%rbp)
    movsd   %xmm0, -248(%rbp)
    movsd   %xmm0, -256(%rbp)
    
.compute_flux_middle_left:
    # Simplified: use F_L
    movsd   -56(%rbp), %xmm0    # rho_L
    movsd   -64(%rbp), %xmm1    # u_L
    movsd   -72(%rbp), %xmm2    # v_L
    movsd   -80(%rbp), %xmm3    # w_L
    movsd   -88(%rbp), %xmm4    # p_L
    movsd   -104(%rbp), %xmm5   # eps_L
    jmp     .compute_flux_components
    
.compute_flux_middle_right:
    # Simplified: use F_R
    movsd   -112(%rbp), %xmm0   # rho_R
    movsd   -120(%rbp), %xmm1   # u_R
    movsd   -128(%rbp), %xmm2   # v_R
    movsd   -136(%rbp), %xmm3   # w_R
    movsd   -144(%rbp), %xmm4   # p_R
    movsd   -160(%rbp), %xmm5   # eps_R
    jmp     .compute_flux_components
    
.apply_artificial_viscosity:
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   -32(%rbp), %xmm0    # cvisc
    movsd   -64(%rbp), %xmm1    # u_L (A)
    movsd   -120(%rbp), %xmm2   # u_R (B)
    subsd   %xmm2, %xmm1        # u_A - u_B
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1        # max(u_A - u_B, 0)
    mulsd   %xmm0, %xmm1        # nu
    movsd   %xmm1, -264(%rbp)   # nu
    
    # E_A = 0.5 * rho_A * |u_A|^2 + eps_A
    # E_B = 0.5 * rho_B * |u_B|^2 + eps_B
    # W_A = (rho_A, rho_A u_A, E_A)
    # W_B = (rho_B, rho_B u_B, E_B)
    # F_visc = nu * (W_A - W_B)
    
    movsd   -264(%rbp), %xmm0   # nu
    
    # Component 0: rho_A - rho_B
    movsd   -56(%rbp), %xmm1    # rho_A
    movsd   -112(%rbp), %xmm2   # rho_B
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   -224(%rbp), %xmm1   # F[0] += nu * (rho_A - rho_B)
    movsd   %xmm1, -224(%rbp)
    
    # Component 1: rho_A u_A - rho_B u_B
    movsd   -56(%rbp), %xmm1    # rho_A
    movsd   -64(%rbp), %xmm2    # u_A
    mulsd   %xmm1, %xmm2
    movsd   -112(%rbp), %xmm1   # rho_B
    movsd   -120(%rbp), %xmm3   # u_B
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   -232(%rbp), %xmm2   # F[1] += nu * (rho_A u_A - rho_B u_B)
    movsd   %xmm2, -232(%rbp)
    
    # Component 2: rho_A v_A - rho_B v_B (E component simplified)
    movsd   -56(%rbp), %xmm1    # rho_A
    movsd   -64(%rbp), %xmm2    # u_A
    movsd   -72(%rbp), %xmm3    # v_A
    movsd   -80(%rbp), %xmm4    # w_A
    
    movsd   %xmm2, %xmm5
    mulsd   %xmm2, %xmm5        # u_A^2
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6        # v_A^2
    addsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    mulsd   %xmm4, %xmm6        # w_A^2
    addsd   %xmm6, %xmm5        # |u_A|^2
    mulsd   $0.5, %xmm5
    mulsd   %xmm1, %xmm5        # 0.5 * rho_A * |u_A|^2
    movsd   -104(%rbp), %xmm6   # eps_A
    addsd   %xmm6, %xmm5        # E_A
    
    movsd   -112(%rbp), %xmm1   # rho_B
    movsd   -120(%rbp), %xmm2   # u_B
    movsd   -128(%rbp), %xmm3   # v_B
    movsd   -136(%rbp), %xmm4   # w_B
    
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6        # u_B^2
    movsd   %xmm3, %xmm7
    mulsd   %xmm3, %xmm7        # v_B^2
    addsd   %xmm7, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   %xmm4, %xmm7        # w_B^2
    addsd   %xmm7, %xmm6        # |u_B|^2
    mulsd   $0.5, %xmm6
    mulsd   %xmm1, %xmm6        # 0.5 * rho_B * |u_B|^2
    movsd   -160(%rbp), %xmm7   # eps_B
    addsd   %xmm7, %xmm6        # E_B
    
    subsd   %xmm6, %xmm5        # E_A - E_B
    movsd   -264(%rbp), %xmm0   # nu
    mulsd   %xmm0, %xmm5
    addsd   -256(%rbp), %xmm5   # F[4] += nu * (E_A - E_B)
    movsd   %xmm5, -256(%rbp)
    
    # Store flux components
    mov     %r9, %rax
    imul    $40, %rax           # 5 * 8 bytes
    
    movsd   -224(%rbp), %xmm0
    movsd   %xmm0, (%rbx, %rax)
    movsd   -232(%rbp), %xmm0
    movsd   %xmm0, 8(%rbx, %rax)
    movsd   -240(%rbp), %xmm0
    movsd   %xmm0, 16(%rbx, %rax)
    movsd   -248(%rbp), %xmm0
    movsd   %xmm0, 24(%rbx, %rax)
    movsd   -256(%rbp), %xmm0
    movsd   %xmm0, 32(%rbx, %rax)
    
    inc     %r9
    jmp     .face_loop
    
.face_loop_end:
    add     $512, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.LC_eta:
    .double 1e-99
.LC_one:
    .double 1.0
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_025:
    .double 0.25
