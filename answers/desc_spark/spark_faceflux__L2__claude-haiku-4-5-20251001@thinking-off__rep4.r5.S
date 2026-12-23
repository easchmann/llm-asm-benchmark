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
    sub     $1024, %rsp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = q
    mov     %rdx, %r14          # r14 = shock
    mov     %r8, %r15           # r15 = flux
    mov     %rcx, %rbx          # rbx = hybrid
    
    movsd   %xmm0, -8(%rbp)     # tiny at -8
    movsd   %xmm1, -16(%rbp)    # smalldens at -16
    movsd   %xmm2, -24(%rbp)    # smallpres at -24
    movsd   %xmm3, -32(%rbp)    # cvisc at -32
    
    # xor     %r9, %r9            # face index = 0
    
.face_loop:
    cmp     $0, %r12
    jle     .face_loop_end
    
    # Process each face 0 to n
    mov     $0, %r9             # face index
    
.loop_faces:
    cmp     %r12, %r9
    jg      .face_loop_end
    
    # Face r9 is between cell A = r9-1 and cell B = r9
    mov     %r9, %r10
    sub     $1, %r10            # A = r9 - 1
    mov     %r9, %r11           # B = r9
    
    # Compute flattening factors first
    # For simplicity in this version, we'll compute reduced reconstruction
    # Get cell values for A and B
    
    # Load cell A (shifted index for guard cells)
    mov     %r10, %rax
    add     $4, %rax            # Account for guard cells
    imul    $56, %rax           # 7 doubles * 8 bytes
    
    # Cell A data
    movsd   0(%r13, %rax), %xmm0    # rho_A
    movsd   8(%r13, %rax), %xmm1    # u_A
    movsd   16(%r13, %rax), %xmm2   # v_A
    movsd   24(%r13, %rax), %xmm3   # w_A
    movsd   32(%r13, %rax), %xmm4   # p_A
    movsd   40(%r13, %rax), %xmm5   # gamma_A
    movsd   48(%r13, %rax), %xmm6   # eps_A
    
    # Store cell A
    movsd   %xmm0, -40(%rbp)    # rho_A
    movsd   %xmm1, -48(%rbp)    # u_A
    movsd   %xmm2, -56(%rbp)    # v_A
    movsd   %xmm3, -64(%rbp)    # w_A
    movsd   %xmm4, -72(%rbp)    # p_A
    movsd   %xmm5, -80(%rbp)    # gamma_A
    movsd   %xmm6, -88(%rbp)    # eps_A
    
    # Load cell B
    mov     %r11, %rax
    add     $4, %rax
    imul    $56, %rax
    
    movsd   0(%r13, %rax), %xmm0    # rho_B
    movsd   8(%r13, %rax), %xmm1    # u_B
    movsd   16(%r13, %rax), %xmm2   # v_B
    movsd   24(%r13, %rax), %xmm3   # w_B
    movsd   32(%r13, %rax), %xmm4   # p_B
    movsd   40(%r13, %rax), %xmm5   # gamma_B
    movsd   48(%r13, %rax), %xmm6   # eps_B
    
    movsd   %xmm0, -96(%rbp)    # rho_B
    movsd   %xmm1, -104(%rbp)   # u_B
    movsd   %xmm2, -112(%rbp)   # v_B
    movsd   %xmm3, -120(%rbp)   # w_B
    movsd   %xmm4, -128(%rbp)   # p_B
    movsd   %xmm5, -136(%rbp)   # gamma_B
    movsd   %xmm6, -144(%rbp)   # eps_B
    
    # For reconstruction, we need cells from A-2 to A+2 and B-2 to B+2
    # Simplified: use A for left, B for right (no actual reconstruction)
    # This is a simplified version - full reconstruction is complex
    
    # Set V_L = cell A, V_R = cell B (cell-center values)
    # Left state (from cell A)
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
    
    # Right state (from cell B)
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
    
    # Check for tiny values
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
    
    # Compute sound speeds: a_s^2 = gamma_s * p_s / rho_s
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
    
    maxsd   %xmx1, %xmm0
    movsd   %xmm0, -288(%rbp)   # S_R
    
    # Check shock flag
    mov     %r10, %rax
    add     $1, %rax
    mov     0(%r14, %rax, 8), %rax
    
    mov     %r11, %rcx
    add     $1, %rcx
    mov     0(%r14, %rcx, 8), %rcx
    
    or      %rcx, %rax
    mov     %rax, -296(%rbp)    # H = shock_A || shock_B
    
    # HLLC Riemann solver
    xorpd   %xmm0, %xmm0
    movsd   -280(%rbp), %xmm1   # S_L
    
    # Compute U_L and U_R
    movsd   -152(%rbp), %xmm2   # rho_L
    movsd   -160(%rbp), %xmm3   # u_L
    movsd   %xmm3, %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -168(%rbp), %xmm4
    movsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    movsd   -176(%rbp), %xmm4
    movsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3        # |u_L|^2
    mulsd   .LC_half(%rip), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   -200(%rbp), %xmm3   # E_L
    movsd   %xmm3, -304(%rbp)
    
    movsd   -208(%rbp), %xmm2   # rho_R
    movsd   -216(%rbp), %xmm3   # u_R
    movsd   %xmm3, %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -224(%rbp), %xmm4
    movsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    movsd   -232(%rbp), %xmm4
    movsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3        # |u_R|^2
    mulsd   .LC_half(%rip), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   -256(%rbp), %xmm3   # E_R
    movsd   %xmm3, -312(%rbp)
    
    # Compute q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    movsd   -208(%rbp), %xmm0   # rho_R
    movsd   -216(%rbp), %xmm1   # u_R
    movsd   -288(%rbp), %xmm2   # S_R
    subsd   %xmm1, %xmm2        # S_R - u_R
    movsd   %xmm2, %xmm3
    mulsd   %xmm0, %xmm3        # rho_R (S_R - u_R)
    movsd   %xmm3, -320(%rbp)
    
    movsd   %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3        # rho_R u_R (S_R - u_R)
    
    movsd   -152(%rbp), %xmm0   # rho_L
    movsd   -160(%rbp), %xmm1   # u_L
    movsd   -280(%rbp), %xmm2   # S_L
    subsd   %xmm1, %xmm2        # S_L - u_L
    movsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4        # rho_L (S_L - u_L)
    movsd   %xmm4, -328(%rbp)
    
    movsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm2, %xmm4        # rho_L u_L (S_L - u_L)
    
    subsd   %xmm4, %xmm3
    
    movsd   -184(%rbp), %xmm0   # p_L
    movsd   -240(%rbp), %xmm1   # p_R
    subsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    
    movsd   -320(%rbp), %xmm0
    movsd   -328(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    
    divsd   %xmm0, %xmm3
    movsd   %xmm3, -336(%rbp)   # q*
    
    # p* = rho_L N_L (q* - u_L) + p_L where N_L = S_L - u_L
    movsd   -328(%rbp), %xmm0   # rho_L (S_L - u_L)
    movsd   -336(%rbp), %xmm1   # q*
    movsd   -160(%rbp), %xmm2   # u_L
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    addsd   -184(%rbp), %xmm0   # p_L
    movsd   %xmm0, -344(%rbp)   # p*
    
    # Compute fluxes based on wave pattern
    comisd  %xmm1, %xmm0
    jbe     .check_sr
    
    # S_L >= 0: use F_L
    call    .compute_flux_l
    jmp     .riemann_done
    
.check_sr:
    movsd   -288(%rbp), %xmm1   # S_R
    xorpd   %xmm0, %xmm0
    comisd  %xmm1, %xmm0
    jae     .use_fr
    
    # S_L < 0 < S_R
    cmp     $0, -296(%rbp)      # Check H
    jne     .hybrid_flux
    
    # Standard HLLC
    call    .compute_hllc
    jmp     .riemann_done
    
.hybrid_flux:
    call    .compute_hllc_hybrid
    jmp     .riemann_done
    
.use_fr:
    # S_R <= 0: use F_R
    call    .compute_flux_r
    
.riemann_done:
    jmp     .add_viscosity
    
.skip_riemann:
    # Zero flux initially
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)
    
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
    movsd   -32(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -352(%rbp)   # nu
    
    # E_A
    movsd   -48(%rbp), %xmm0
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
    movsd   %xmm0, -360(%rbp)   # E_A
    
    # E_B
    movsd   -104(%rbp), %xmm0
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
    movsd   %xmm0, -368(%rbp)   # E_B
    
    # Add nu * (W_A - W_B)
    movsd   -352(%rbp), %xmm0   # nu
    
    movsd   -40(%rbp), %xmm1
    movsd   -96(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   0(%r15), %xmm1
    movsd   %xmm1, 0(%r15)
    
    movsd   -40(%rbp), %xmm1
    movsd   -48(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -96(%rbp), %xmm2
    movsd   -104(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -352(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   8(%r15), %xmm1
    movsd   %xmm1, 8(%r15)
    
    movsd   -40(%rbp), %xmm1
    movsd   -56(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -96(%rbp), %xmm2
    movsd   -112(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -352(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   16(%r15), %xmm1
    movsd   %xmm1, 16(%r15)
    
    movsd   -40(%rbp), %xmm1
    movsd   -64(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -96(%rbp), %xmm2
    movsd   -120(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -352(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   24(%r15), %xmm1
    movsd   %xmm1, 24(%r15)
    
    movsd   -360(%rbp), %xmm1
    movsd   -368(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -352(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   32(%r15), %xmm1
    movsd   %xmm1, 32(%r15)
    
.next_face:
    add     $40, %r15
    add     $1, %r9
    jmp     .loop_faces
    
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
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2        # rho_L * u_L
    movsd   %xmm2, 0(%r15)
    
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2        # u_L^2
    movsd   %xmm0, %xmm3
    mulsd   %xmm2, %xmm3        # rho_L u_L^2
    addsd   -184(%rbp), %xmm3   # + p_L
    movsd   %xmm3, 8(%r15)
    
    movsd   %xmm2, %xmm3
    movsd   -168(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, 16(%r15)
    
    movsd   %xmm2, %xmm3
    movsd   -176(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, 24(%r15)
    
    movsd   -304(%rbp), %xmm3   # E_L
    addsd   -184(%rbp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 32(%r15)
    
    ret

# Compute F_R (right flux)
.compute_flux_r:
    movsd   -208(%rbp), %xmm0   # rho_R
    movsd   -216(%rbp), %xmm1   # u_R
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2        # rho_R * u_R
    movsd   %xmm2, 0(%r15)
    
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2        # u_R^2
    movsd   %xmm0, %xmm3
    mulsd   %xmm2, %xmm3        # rho_R u_R^2
    addsd   -240(%rbp), %xmm3   # + p_R
    movsd   %xmm3, 8(%r15)
    
    movsd   %xmm2, %xmm3
    movsd   -224(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, 16(%r15)
    
    movsd   %xmm2, %xmm3
    movsd   -232(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, 24(%r15)
    
    movsd   -312(%rbp), %xmm3   # E_R
    addsd   -240(%rbp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 32(%r15)
    
    ret

# Compute standard HLLC flux
.compute_hllc:
    # Save F_L
    movsd   0(%r15), %xmm0
    movsd   %xmm0, -376(%rbp)
    movsd   8(%r15), %xmm0
    movsd   %xmm0, -384(%rbp)
    movsd   16(%r15), %xmm0
    movsd   %xmm0, -392(%rbp)
    movsd   24(%r15), %xmm0
    movsd   %xmm0, -400(%rbp)
    movsd   32(%r15), %xmm0
    movsd   %xmm0, -408(%rbp)
    
    # Compute F_R
    call    .compute_flux_r
    
    # Save F_R
    movsd   0(%r15), %xmm0
    movsd   %xmm0, -416(%rbp)
    movsd   8(%r15), %xmm0
    movsd   %xmm0, -424(%rbp)
    movsd   16(%r15), %xmm0
    movsd   %xmm0, -432(%rbp)
    movsd   24(%r15), %xmm0
    movsd   %xmm0, -440(%rbp)
    movsd   32(%r15), %xmm0
    movsd   %xmm0, -448(%rbp)
    
    # Determine which formula to use based on q*
    movsd   -336(%rbp), %xmm0   # q*
    xorpd   %xmm1, %xmm1
    
    comisd  %xmm0, %xmm1
    jbe     .hllc_qstar_positive
    
    # q* < 0: use right flux region
    movsd   -280(%rbp), %xmm0   # S_L
    xorpd   %xmm1, %xmm1
    comisd  %xmm0, %xmm1
    ja      .hllc_case_sr
    
    # S_L < 0, q* < 0: F_R + S_R (U*_R - U_R)
    call    .compute_star_r
    jmp     .hllc_end_compute
    
.hllc_case_sr:
    # S_L >= 0, q* < 0: use F_L
    movsd   -376(%rbp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   -384(%rbp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   -392(%rbp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   -400(%rbp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   -408(%rbp), %xmm0
    movsd   %xmm0, 32(%r15)
    ret
    
.hllc_qstar_positive:
    # q* >= 0: check S_L
    movsd   -280(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm0, %xmm1
    ja      .hllc_sl_positive
    
    # S_L < 0, q* >= 0: F_L + S_L (U*_L - U_L)
    call    .compute_star_l
    jmp     .hllc_end_compute
    
.hllc_sl_positive:
    # S_L >= 0, q* >= 0: use F_L
    movsd   -376(%rbp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   -384(%rbp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   -392(%rbp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   -400(%rbp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   -408(%rbp), %xmm0
    movsd   %xmm0, 32(%r15)
    
.hllc_end_compute:
    ret

# Compute star state L and apply formula
.compute_star_l:
    # U*_L = (rho_L N_L / D_L, rho_L N_L q* / D_L, rho_L v_L N_L / D_L, rho_L w_L N_L / D_L, (E_L N_L + p* q* - p_L u_L) / D_L)
    # where N_L = S_L - u_L, D_L = S_L - q*
    
    movsd   -328(%rbp), %xmm0   # rho_L (S_L - u_L) = rho_L * N_L
    movsd   -280(%rbp), %xmm1   # S_L
    movsd   -336(%rbp), %xmm2   # q*
    subsd   %xmm2, %xmm1        # D_L = S_L - q*
    movsd   %xmm1, -456(%rbp)
    
    movsd   %xmm0, %xmm1
    divsd   -456(%rbp), %xmm1   # rho_L N_L / D_L
    
    # mass flux component
    movsd   -280(%rbp), %xmm3
    movsd   -376(%rbp), %xmm4
    mulsd   %xmm3, %xmm4        # S_L * F_L[0]
    
    movsd   %xmm1, %xmm5
    subsd   -152(%rbp), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 0(%r15)
    
    # x-momentum
    movsd   %xmm0, %xmm3
    movsd   -336(%rbp), %xmm4
    mulsd   %xmm4, %xmm3        # rho_L N_L q*
    divsd   -456(%rbp), %xmm3   # rho_L N_L q* / D_L
    
    movsd   -280(%rbp), %xmm4
    movsd   -384(%rbp), %xmm5
    mulsd   %xmm4, %xmm5        # S_L * F_L[1]
    
    movsd   %xmm3, %xmm6
    movsd   -152(%rbp), %xmm7
    movsd   -160(%rbp), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 8(%r15)
    
    # y-momentum
    movsd   %xmm0, %xmm3
    movsd   -168(%rbp), %xmm4
    mulsd   %xmm4, %xmm3        # rho_L v_L N_L
    divsd   -456(%rbp), %xmm3   # rho_L v_L N_L / D_L
    
    movsd   -280(%rbp), %xmm4
    movsd   -392(%rbp), %xmm5
    mulsd   %xmm4, %xmm5        # S_L * F_L[2]
    
    movsd   %xmm3, %xmm6
    movsd   -152(%rbp), %xmm7
    movsd   -168(%rbp), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    movsd   -280(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 16(%r15)
    
    # z-momentum
    movsd   %xmm0, %xmm3
    movsd   -176(%rbp), %xmm4
    mulsd   %xmm4, %xmm3        # rho_L w_L N_L
    divsd   -456(%rbp), %xmm3   # rho_L w_L N_L / D_L
    
    movsd   -280(%rbp), %xmm4
    movsd   -400(%rbp), %xmm5
    mulsd   %xmm4, %xmm5        # S_L * F_L[3]
    
    movsd   %xmm3, %xmm6
    movsd   -152(%rbp), %xmm7
    movsd   -176(%rbp), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    movsd   -280(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 24(%r15)
    
    # energy
    movsd   -328(%rbp), %xmm0   # rho_L N_L
    movsd   -304(%rbp), %xmm1   # E_L
    mulsd   %xmm1, %xmm0        # E_L rho_L N_L
    
    movsd   -344(%rbp), %xmm1   # p*
    movsd   -336(%rbp), %xmm2   # q*
    mulsd   %xmm2, %xmm1        # p* q*
    addsd   %xmm1, %xmm0
    
    movsd   -152(%rbp), %xmm1
    movsd   -160(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -184(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0        # - p_L u_L
    divsd   -456(%rbp), %xmm0
    
    movsd   -280(%rbp), %xmm1
    movsd   -408(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, 32(%r15)
    
    ret

# Compute star state R and apply formula
.compute_star_r:
    # Similar to star L but for right side
    movsd   -320(%rbp), %xmm0   # rho_R (S_R - u_R) = rho_R * N_R
    movsd   -288(%rbp), %xmm1   # S_R
    movsd   -336(%rbp), %xmm2   # q*
    subsd   %xmm2, %xmm1        # D_R = S_R - q*
    movsd   %xmm1, -456(%rbp)
    
    movsd   %xmm0, %xmm1
    divsd   -456(%rbp), %xmm1   # rho_R N_R / D_R
    
    # mass flux
    movsd   -288(%rbp), %xmm3
    movsd   -416(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    
    movsd   %xmm1, %xmm5
    movsd   -208(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 0(%r15)
    
    # x-momentum
    movsd   %xmm0, %xmm3
    movsd   -336(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    divsd   -456(%rbp), %xmm3
    
    movsd   -288(%rbp), %xmm4
    movsd   -424(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    
    movsd   %xmm3, %xmm6
    movsd   -208(%rbp), %xmm7
    movsd   -216(%rbp), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 8(%r15)
    
    # y-momentum
    movsd   %xmm0, %xmm3
    movsd   -224(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    divsd   -456(%rbp), %xmm3
    
    movsd   -288(%rbp), %xmm4
    movsd   -432(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    
    movsd   %xmm3, %xmm6
    movsd   -208(%rbp), %xmm7
    movsd   -224(%rbp), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    movsd   -288(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 16(%r15)
    
    # z-momentum
    movsd   %xmm0, %xmm3
    movsd   -232(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    divsd   -456(%rbp), %xmm3
    
    movsd   -288(%rbp), %xmm4
    movsd   -440(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    
    movsd   %xmm3, %xmm6
    movsd   -208(%rbp), %xmm7
    movsd   -232(%rbp), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    movsd   -288(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 24(%r15)
    
    # energy
    movsd   -320(%rbp), %xmm0   # rho_R N_R
    movsd   -312(%rbp), %xmm1   # E_R
    mulsd   %xmm1, %xmm0
    
    movsd   -344(%rbp), %xmm1   # p*
    movsd   -336(%rbp), %xmm2   # q*
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    movsd   -208(%rbp), %xmm1
    movsd   -216(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -240(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    divsd   -456(%rbp), %xmm0
    
    movsd   -288(%rbp), %xmm1
    movsd   -448(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, 32(%r15)
    
    ret

# Compute hybrid HLLC flux
.compute_hllc_hybrid:
    movsd   -280(%rbp), %xmm0   # S_L
    xorpd   %xmm1, %xmm1
    
    # S_L > 0: use F_L
    comisd  %xmm0, %xmm1
    ja      .hybrid_compute_fl
    
    # S_L <= 0
    movsd   -288(%rbp), %xmm0   # S_R
    comisd  %xmm0, %xmm1
    jae     .hybrid_compute_fr
    
    # S_L < 0 < S_R: use averaged formula
    call    .compute_flux_l
    movsd   0(%r15), %xmm0
    movsd   %xmm0, -376(%rbp)
    movsd   8(%r15), %xmm0
    movsd   %xmm0, -384(%rbp)
    movsd   16(%r15), %xmm0
    movsd   %xmm0, -392(%rbp)
    movsd   24(%r15), %xmm0
    movsd   %xmm0, -400(%rbp)
    movsd   32(%r15), %xmm0
    movsd   %xmm0, -408(%rbp)
    
    call    .compute_flux_r
    movsd   0(%r15), %xmm0
    movsd   %xmm0, -416(%rbp)
    movsd   8(%r15), %xmm0
    movsd   %xmm0, -424(%rbp)
    movsd   16(%r15), %xmm0
    movsd   %xmm0, -432(%rbp)
    movsd   24(%r15), %xmm0
    movsd   %xmm0, -440(%rbp)
    movsd   32(%r15), %xmm0
    movsd   %xmm0, -448(%rbp)
    
    # F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    movsd   -288(%rbp), %xmm0   # S_R
    movsd   -280(%rbp), %xmm1   # S_L
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -456(%rbp)
    
    movsd   -288(%rbp), %xmm0
    movsd   -376(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -280(%rbp), %xmm2
    movsd   -416(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    subsd   %xmm3, %xmm1
    
    movsd   -288(%rbp), %xmm3
    movsd   -280(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -208(%rbp), %xmm4
    movsd   -152(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    
    divsd   -456(%rbp), %xmm1
    movsd   %xmm1, 0(%r15)
    
    movsd   -288(%rbp), %xmm0
    movsd   -384(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -280(%rbp), %xmm2
    movsd   -424(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    subsd   %xmm3, %xmm1
    
    movsd   -288(%rbp), %xmm3
    movsd   -280(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    
    movsd   -208(%rbp), %xmm4
    movsd   -216(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   -152(%rbp), %xmm5
    movsd   -160(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    
    divsd   -456(%rbp), %xmm1
    movsd   %xmm1, 8(%r15)
    
    movsd   -288(%rbp), %xmm0
    movsd   -392(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -280(%rbp), %xmm2
    movsd   -432(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    subsd   %xmm3, %xmm1
    
    movsd   -288(%rbp), %xmm3
    movsd   -280(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    
    movsd   -208(%rbp), %xmm4
    movsd   -224(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   -152(%rbp), %xmm5
    movsd   -168(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    
    divsd   -456(%rbp), %xmm1
    movsd   %xmm1, 16(%r15)
    
    movsd   -288(%rbp), %xmm0
    movsd   -400(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -280(%rbp), %xmm2
    movsd   -440(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    subsd   %xmm3, %xmm1
    
    movsd   -288(%rbp), %xmm3
    movsd   -280(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    
    movsd   -208(%rbp), %xmm4
    movsd   -232(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   -152(%rbp), %xmm5
    movsd   -176(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    
    divsd   -456(%rbp), %xmm1
    movsd   %xmm1, 24(%r15)
    
    movsd   -288(%rbp), %xmm0
    movsd   -408(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -280(%rbp), %xmm2
    movsd   -448(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    subsd   %xmm3, %xmm1
    
    movsd   -288(%rbp), %xmm3
    movsd   -280(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    
    movsd   -312(%rbp), %xmm4
    movsd   -304(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    
    divsd   -456(%rbp), %xmm1
    movsd   %xmm1, 32(%r15)
    
    ret
    
.hybrid_compute_fl:
    call    .compute_flux_l
    ret
    
.hybrid_compute_fr:
    call    .compute_flux_r
    ret

.data
.LC_half:   .double 0.5
