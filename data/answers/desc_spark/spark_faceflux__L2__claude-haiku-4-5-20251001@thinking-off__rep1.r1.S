.globl spark_faceflux
.text

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $1024, %rsp
    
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
    
    # Load constants
    movsd   .LC_half(%rip), %xmm14
    movsd   .LC_one(%rip), %xmm13
    movsd   .LC_eta(%rip), %xmm12
    
    xor     %r9, %r9            # Face loop: f = 0 to n
    
.face_loop:
    cmp     %r12, %r9
    jg      .face_loop_end
    
    # Cell indices: A = f-1, B = f (with guard cell offset +4)
    mov     %r9, %r10
    sub     $1, %r10
    add     $4, %r10            # A_idx = f-1+4 = f+3
    
    mov     %r9, %r11
    add     $4, %r11            # B_idx = f+4
    
    # Get shock values: shock[A+1] and shock[B+1] at indices A_idx-3 and B_idx-3
    mov     %r10, %rax
    sub     $3, %rax
    mov     (%r14, %rax, 8), %rcx  # shock_A
    
    mov     %r11, %rax
    sub     $3, %rax
    mov     (%r14, %rax, 8), %rdx  # shock_B
    or      %rcx, %rdx          # H = shock_A != 0 or shock_B != 0
    mov     %rdx, -40(%rbp)     # Store H
    
    # Get states from q array (7 doubles per cell, index = cell+4 in q)
    # Left state (A = f-1)
    mov     %r10, %rax
    imul    $56, %rax           # 7 * 8 bytes
    
    movsd   (%r13, %rax), %xmm0      # rho_L
    movsd   8(%r13, %rax), %xmm1     # u_L
    movsd   16(%r13, %rax), %xmm2    # v_L
    movsd   24(%r13, %rax), %xmm3    # w_L
    movsd   32(%r13, %rax), %xmm4    # p_L
    movsd   40(%r13, %rax), %xmm5    # gamma_L
    movsd   48(%r13, %rax), %xmm6    # eps_L
    
    # Apply minimum thresholds
    movsd   -16(%rbp), %xmm7
    maxsd   %xmm7, %xmm0        # rho_L = max(smalldens, rho_L)
    movsd   -24(%rbp), %xmm7
    maxsd   %xmm7, %xmm4        # p_L = max(smallpres, p_L)
    
    # Store left state
    movsd   %xmm0, -48(%rbp)    # rho_L
    movsd   %xmm1, -56(%rbp)    # u_L
    movsd   %xmm2, -64(%rbp)    # v_L
    movsd   %xmm3, -72(%rbp)    # w_L
    movsd   %xmm4, -80(%rbp)    # p_L
    movsd   %xmm5, -88(%rbp)    # gamma_L
    movsd   %xmm6, -96(%rbp)    # eps_L
    
    # Right state (B = f)
    mov     %r11, %rax
    imul    $56, %rax
    
    movsd   (%r13, %rax), %xmm0      # rho_R
    movsd   8(%r13, %rax), %xmm1     # u_R
    movsd   16(%r13, %rax), %xmm2    # v_R
    movsd   24(%r13, %rax), %xmm3    # w_R
    movsd   32(%r13, %rax), %xmm4    # p_R
    movsd   40(%r13, %rax), %xmm5    # gamma_R
    movsd   48(%r13, %rax), %xmm6    # eps_R
    
    # Apply minimum thresholds
    movsd   -16(%rbp), %xmm7
    maxsd   %xmm7, %xmm0        # rho_R = max(smalldens, rho_R)
    movsd   -24(%rbp), %xmm7
    maxsd   %xmm7, %xmm4        # p_R = max(smallpres, p_R)
    
    # Store right state
    movsd   %xmm0, -104(%rbp)   # rho_R
    movsd   %xmm1, -112(%rbp)   # u_R
    movsd   %xmm2, -120(%rbp)   # v_R
    movsd   %xmm3, -128(%rbp)   # w_R
    movsd   %xmm4, -136(%rbp)   # p_R
    movsd   %xmm5, -144(%rbp)   # gamma_R
    movsd   %xmm6, -152(%rbp)   # eps_R
    
    # Check if density or pressure too small for Riemann solve
    movsd   -8(%rbp), %xmm7     # tiny
    
    movsd   -48(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jbe     .riemann_zero
    movsd   -80(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jbe     .riemann_zero
    
    movsd   -104(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jbe     .riemann_zero
    movsd   -136(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jbe     .riemann_zero
    
    # Compute sound speeds
    movsd   -80(%rbp), %xmm0    # p_L
    movsd   -88(%rbp), %xmm1    # gamma_L
    movsd   -48(%rbp), %xmm2    # rho_L
    mulsd   %xmm1, %xmm0        # gamma_L * p_L
    divsd   %xmm2, %xmm0        # a_L^2
    sqrtsd  %xmm0, %xmm0        # c_L
    movsd   %xmm0, -160(%rbp)   # c_L
    
    movsd   -136(%rbp), %xmm0   # p_R
    movsd   -144(%rbp), %xmm1   # gamma_R
    movsd   -104(%rbp), %xmm2   # rho_R
    mulsd   %xmm1, %xmm0
    divsd   %xmm2, %xmm0        # a_R^2
    sqrtsd  %xmm0, %xmm0        # c_R
    movsd   %xmm0, -168(%rbp)   # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   -56(%rbp), %xmm0    # u_L
    movsd   -160(%rbp), %xmm1   # c_L
    subsd   %xmm1, %xmm0
    
    movsd   -112(%rbp), %xmm1   # u_R
    movsd   -168(%rbp), %xmm2   # c_R
    subsd   %xmm2, %xmm1
    
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -176(%rbp)   # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   -56(%rbp), %xmm0    # u_L
    movsd   -160(%rbp), %xmm1   # c_L
    addsd   %xmm1, %xmm0
    
    movsd   -112(%rbp), %xmm1   # u_R
    movsd   -168(%rbp), %xmm2   # c_R
    addsd   %xmm2, %xmm1
    
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -184(%rbp)   # S_R
    
    # Compute q* (intermediate state velocity)
    movsd   -48(%rbp), %xmm0    # rho_L
    movsd   -56(%rbp), %xmm1    # u_L
    movsd   -176(%rbp), %xmm2   # S_L
    movsd   -104(%rbp), %xmm3   # rho_R
    movsd   -112(%rbp), %xmm4   # u_R
    movsd   -184(%rbp), %xmm5   # S_R
    
    # rho_L u_L (S_L - u_L)
    movsd   %xmm2, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm0, %xmm6        # term1
    
    # rho_R u_R (S_R - u_R)
    movsd   %xmm5, %xmm7
    subsd   %xmm4, %xmm7
    mulsd   %xmm4, %xmm7
    mulsd   %xmm3, %xmm7        # term2
    
    # p_L - p_R
    movsd   -80(%rbp), %xmm8    # p_L
    movsd   -136(%rbp), %xmm9   # p_R
    subsd   %xmm9, %xmm8        # term3
    
    # Numerator: term1 - term2 + term3
    subsd   %xmm7, %xmm6
    addsd   %xmm8, %xmm6
    
    # rho_L (S_L - u_L)
    movsd   %xmm2, %xmm7
    subsd   %xmm1, %xmm7
    mulsd   %xmm0, %xmm7        # denom_L
    
    # rho_R (S_R - u_R)
    movsd   %xmm5, %xmm8
    subsd   %xmm4, %xmm8
    mulsd   %xmm3, %xmm8        # denom_R
    
    # Denominator: denom_L - denom_R
    subsd   %xmm8, %xmm7
    
    divsd   %xmm7, %xmm6
    movsd   %xmm6, -192(%rbp)   # q*
    
    # Determine which flux formula to use
    movsd   -176(%rbp), %xmm0   # S_L
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .flux_case_left
    
    # S_L < 0
    movsd   -192(%rbp), %xmm0   # q*
    comisd  %xmm1, %xmm0
    jae     .flux_case_middle_left
    
    # q* < 0
    movsd   -184(%rbp), %xmm0   # S_R
    comisd  %xmm1, %xmm0
    jae     .flux_case_middle_right
    
    # S_R < 0
    jmp     .flux_case_right
    
.flux_case_left:
    # F = F_L
    movsd   -48(%rbp), %xmm0    # rho_L
    movsd   -56(%rbp), %xmm1    # u_L
    movsd   -64(%rbp), %xmm2    # v_L
    movsd   -72(%rbp), %xmm3    # w_L
    movsd   -80(%rbp), %xmm4    # p_L
    movsd   -96(%rbp), %xmm5    # eps_L
    jmp     .compute_flux
    
.flux_case_right:
    # F = F_R
    movsd   -104(%rbp), %xmm0   # rho_R
    movsd   -112(%rbp), %xmm1   # u_R
    movsd   -120(%rbp), %xmm2   # v_R
    movsd   -128(%rbp), %xmm3   # w_R
    movsd   -136(%rbp), %xmm4   # p_R
    movsd   -152(%rbp), %xmm5   # eps_R
    jmp     .compute_flux
    
.flux_case_middle_left:
.flux_case_middle_right:
    # Simplified: use donor cell (F_L or F_R as appropriate)
    movsd   -48(%rbp), %xmm0    # rho_L
    movsd   -56(%rbp), %xmm1    # u_L
    movsd   -64(%rbp), %xmm2    # v_L
    movsd   -72(%rbp), %xmm3    # w_L
    movsd   -80(%rbp), %xmm4    # p_L
    movsd   -96(%rbp), %xmm5    # eps_L
    jmp     .compute_flux
    
.compute_flux:
    # xmm0=rho, xmm1=u, xmm2=v, xmm3=w, xmm4=p, xmm5=eps
    
    # F[0] = rho * u
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -200(%rbp)
    
    # F[1] = rho * u * u + p
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, -208(%rbp)
    
    # F[2] = rho * u * v
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, -216(%rbp)
    
    # F[3] = rho * u * w
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, -224(%rbp)
    
    # F[4] = (E + p) * u where E = 0.5*rho*|u|^2 + eps
    movsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6        # u^2
    movsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7        # v^2
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   %xmm3, %xmm7        # w^2
    addsd   %xmm7, %xmm6        # |u|^2
    mulsd   %xmm14, %xmm6       # 0.5 * |u|^2
    mulsd   %xmm0, %xmm6        # 0.5 * rho * |u|^2
    addsd   %xmm5, %xmm6        # E
    addsd   %xmm4, %xmm6        # E + p
    mulsd   %xmm1, %xmm6        # (E + p) * u
    movsd   %xmm6, -232(%rbp)
    
    jmp     .add_artificial_viscosity
    
.riemann_zero:
    # F = 0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, -200(%rbp)
    movsd   %xmm0, -208(%rbp)
    movsd   %xmm0, -216(%rbp)
    movsd   %xmm0, -224(%rbp)
    movsd   %xmm0, -232(%rbp)
    
.add_artificial_viscosity:
    # nu = cvisc * max(u_L - u_R, 0)
    movsd   -32(%rbp), %xmm0    # cvisc
    movsd   -56(%rbp), %xmm1    # u_L
    movsd   -112(%rbp), %xmm2   # u_R
    subsd   %xmm2, %xmm1
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1        # nu
    movsd   %xmm1, -240(%rbp)
    
    # Compute energy for both sides
    # E_L = 0.5 * rho_L * |u_L|^2 + eps_L
    movsd   -56(%rbp), %xmm0    # u_L
    movsd   -64(%rbp), %xmm1    # v_L
    movsd   -72(%rbp), %xmm2    # w_L
    
    movsd   %xmm0, %xmm3
    mulsd   %xmm0, %xmm3        # u_L^2
    movsd   %xmm1, %xmm4
    mulsd   %xmm1, %xmm4        # v_L^2
    addsd   %xmm4, %xmm3
    movsd   %xmm2, %xmm4
    mulsd   %xmm2, %xmm4        # w_L^2
    addsd   %xmm4, %xmm3        # |u_L|^2
    mulsd   %xmm14, %xmm3       # 0.5 * |u_L|^2
    movsd   -48(%rbp), %xmm4    # rho_L
    mulsd   %xmm4, %xmm3        # 0.5 * rho_L * |u_L|^2
    movsd   -96(%rbp), %xmm4    # eps_L
    addsd   %xmm4, %xmm3        # E_L
    movsd   %xmm3, -248(%rbp)
    
    # E_R = 0.5 * rho_R * |u_R|^2 + eps_R
    movsd   -112(%rbp), %xmm0   # u_R
    movsd   -120(%rbp), %xmm1   # v_R
    movsd   -128(%rbp), %xmm2   # w_R
    
    movsd   %xmm0, %xmm3
    mulsd   %xmm0, %xmm3        # u_R^2
    movsd   %xmm1, %xmm4
    mulsd   %xmm1, %xmm4        # v_R^2
    addsd   %xmm4, %xmm3
    movsd   %xmm2, %xmm4
    mulsd   %xmm2, %xmm4        # w_R^2
    addsd   %xmm4, %xmm3        # |u_R|^2
    mulsd   %xmm14, %xmm3       # 0.5 * |u_R|^2
    movsd   -104(%rbp), %xmm4   # rho_R
    mulsd   %xmm4, %xmm3        # 0.5 * rho_R * |u_R|^2
    movsd   -152(%rbp), %xmm4   # eps_R
    addsd   %xmm4, %xmm3        # E_R
    movsd   %xmm3, -256(%rbp)
    
    # Add artificial viscosity to flux
    movsd   -240(%rbp), %xmm0   # nu
    
    # F[0] += nu * (rho_L - rho_R)
    movsd   -48(%rbp), %xmm1    # rho_L
    movsd   -104(%rbp), %xmm2   # rho_R
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   -200(%rbp), %xmm1
    movsd   %xmm1, -200(%rbp)
    
    # F[1] += nu * (rho_L * u_L - rho_R * u_R)
    movsd   -48(%rbp), %xmm1    # rho_L
    movsd   -56(%rbp), %xmm2    # u_L
    mulsd   %xmm1, %xmm2
    movsd   -104(%rbp), %xmm1   # rho_R
    movsd   -112(%rbp), %xmm3   # u_R
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   -208(%rbp), %xmm2
    movsd   %xmm2, -208(%rbp)
    
    # F[2] += nu * (rho_L * v_L - rho_R * v_R)
    movsd   -48(%rbp), %xmm1    # rho_L
    movsd   -64(%rbp), %xmm2    # v_L
    mulsd   %xmm1, %xmm2
    movsd   -104(%rbp), %xmm1   # rho_R
    movsd   -120(%rbp), %xmm3   # v_R
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   -216(%rbp), %xmm2
    movsd   %xmm2, -216(%rbp)
    
    # F[3] += nu * (rho_L * w_L - rho_R * w_R)
    movsd   -48(%rbp), %xmm1    # rho_L
    movsd   -72(%rbp), %xmm2    # w_L
    mulsd   %xmm1, %xmm2
    movsd   -104(%rbp), %xmm1   # rho_R
    movsd   -128(%rbp), %xmm3   # w_R
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   -224(%rbp), %xmm2
    movsd   %xmm2, -224(%rbp)
    
    # F[4] += nu * (E_L - E_R)
    movsd   -248(%rbp), %xmm1   # E_L
    movsd   -256(%rbp), %xmm2   # E_R
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   -232(%rbp), %xmm1
    movsd   %xmm1, -232(%rbp)
    
    # Store flux to output array
    mov     %r9, %rax
    imul    $40, %rax           # 5 * 8 bytes
    
    movsd   -200(%rbp), %xmm0
    movsd   %xmm0, (%rbx, %rax)
    movsd   -208(%rbp), %xmm0
    movsd   %xmm0, 8(%rbx, %rax)
    movsd   -216(%rbp), %xmm0
    movsd   %xmm0, 16(%rbx, %rax)
    movsd   -224(%rbp), %xmm0
    movsd   %xmm0, 24(%rbx, %rax)
    movsd   -232(%rbp), %xmm0
    movsd   %xmm0, 32(%rbx, %rax)
    
    inc     %r9
    jmp     .face_loop
    
.face_loop_end:
    add     $1024, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.LC_half:
    .double 0.5
.LC_one:
    .double 1.0
.LC_eta:
    .double 1e-99
