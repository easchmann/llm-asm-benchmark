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
    
    # Save parameters
    mov     %rdi, -8(%rbp)      # n
    mov     %rsi, -16(%rbp)     # q
    mov     %rdx, -24(%rbp)     # shock
    mov     %rcx, -32(%rbp)     # hybrid
    movsd   %xmm0, -40(%rbp)    # tiny
    movsd   %xmm1, -48(%rbp)    # smalldens
    movsd   %xmm2, -56(%rbp)    # smallpres
    movsd   %xmm3, -64(%rbp)    # cvisc
    mov     %r8, -72(%rbp)      # flux
    
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = q
    mov     %rdx, %r14          # r14 = shock
    mov     %r8, %r15           # r15 = flux
    
    # Compute flattening for each cell C from -1 to n
    # Store flat[i] at offset for cell i+1 (-1 <= C <= n means indices 0 to n+1)
    
    mov     $-1, %rbx           # rbx = C (cell index)
    
.flatten_loop:
    cmp     %r12, %rbx
    jg      .flatten_done
    
    # Compute flattening factor for cell C at index rbx
    # flat_C = min(flat~_{C-1}, flat~_C, flat~_{C+1})
    
    # For now, use flat_C = 1.0 (no flattening) as simplified version
    # This is temporary - full flattening would go here
    
    movsd   .LC_one(%rip), %xmm0
    mov     %rbx, %rax
    add     $1, %rax            # index for flat array storage
    mov     $8, %rcx
    imul    %rcx, %rax          # offset into flat array
    movsd   %xmm0, -200(%rbp, %rax)  # store flattening factor
    
    add     $1, %rbx
    jmp     .flatten_loop
    
.flatten_done:
    # Main face loop: process faces 0 to n
    xor     %rbx, %rbx          # rbx = face index
    
.face_loop:
    cmp     %r12, %rbx
    jg      .face_loop_end
    
    # Face rbx is between cell A = rbx-1 and cell B = rbx
    mov     %rbx, %r9           # r9 = face index
    sub     $1, %r9             # r9 = A = rbx-1
    mov     %rbx, %r10          # r10 = B = rbx
    
    # Load cell A state
    mov     %r9, %rax
    add     $4, %rax
    imul    $56, %rax
    lea     0(%r13, %rax), %rsi
    
    movsd   0(%rsi), %xmm8      # rho_A
    movsd   8(%rsi), %xmm9      # u_A
    movsd   16(%rsi), %xmm10    # v_A
    movsd   24(%rsi), %xmm11    # w_A
    movsd   32(%rsi), %xmm12    # p_A
    movsd   40(%rsi), %xmm13    # gamma_A
    movsd   48(%rsi), %xmm14    # eps_A
    
    # Load cell B state
    mov     %r10, %rax
    add     $4, %rax
    imul    $56, %rax
    lea     0(%r13, %rax), %rsi
    
    movsd   0(%rsi), %xmm0      # rho_B
    movsd   %xmm0, -80(%rbp)    # stack: rho_B
    movsd   8(%rsi), %xmm0
    movsd   %xmm0, -88(%rbp)    # u_B
    movsd   16(%rsi), %xmm0
    movsd   %xmm0, -96(%rbp)    # v_B
    movsd   24(%rsi), %xmm0
    movsd   %xmm0, -104(%rbp)   # w_B
    movsd   32(%rsi), %xmm0
    movsd   %xmm0, -112(%rbp)   # p_B
    movsd   40(%rsi), %xmm0
    movsd   %xmm0, -120(%rbp)   # gamma_B
    movsd   48(%rsi), %xmm0
    movsd   %xmm0, -128(%rbp)   # eps_B
    
    # Reconstruction (simplified - use piecewise linear)
    # Left state at face: Q+_A, Right state: Q-_B
    # For now, just use cell-center values
    # This is where WENO reconstruction should go
    
    movsd   %xmm8, -136(%rbp)   # rho_L = rho_A
    movsd   %xmm9, -144(%rbp)   # u_L = u_A
    movsd   %xmm10, -152(%rbp)  # v_L = v_A
    movsd   %xmm11, -160(%rbp)  # w_L = w_A
    movsd   %xmm12, -168(%rbp)  # p_L = p_A
    movsd   %xmm13, -176(%rbp)  # gamma_L = gamma_A
    movsd   %xmm14, -184(%rbp)  # eps_L = eps_A
    
    movsd   -80(%rbp), %xmm0
    movsd   %xmm0, -192(%rbp)   # rho_R = rho_B
    movsd   -88(%rbp), %xmm0
    movsd   %xmm0, -200(%rbp)   # u_R = u_B
    movsd   -96(%rbp), %xmm0
    movsd   %xmm0, -208(%rbp)   # v_R = v_B
    movsd   -104(%rbp), %xmm0
    movsd   %xmm0, -216(%rbp)   # w_R = w_B
    movsd   -112(%rbp), %xmm0
    movsd   %xmm0, -224(%rbp)   # p_R = p_B
    movsd   -120(%rbp), %xmm0
    movsd   %xmm0, -232(%rbp)   # gamma_R = gamma_B
    movsd   -128(%rbp), %xmm0
    movsd   %xmm0, -240(%rbp)   # eps_R = eps_B
    
    # Floor densities and pressures
    movsd   -48(%rbp), %xmm0    # smalldens
    movsd   -136(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -136(%rbp)
    
    movsd   -192(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -192(%rbp)
    
    movsd   -56(%rbp), %xmm0    # smallpres
    movsd   -168(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -168(%rbp)
    
    movsd   -224(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -224(%rbp)
    
    # Check for tiny densities/pressures
    movsd   -40(%rbp), %xmm0    # tiny
    xorpd   %xmm1, %xmm1
    
    movsd   -136(%rbp), %xmm2
    ucomisd %xmm0, %xmm2
    ja      .rho_l_ok
    movsd   %xmm1, -248(%rbp)   # zero flux marker
    jmp     .face_next
.rho_l_ok:
    
    movsd   -192(%rbp), %xmm2
    ucomisd %xmm0, %xmm2
    ja      .rho_r_ok
    movsd   %xmm1, -248(%rbp)
    jmp     .face_next
.rho_r_ok:
    
    movsd   -168(%rbp), %xmm2
    ucomisd %xmm0, %xmm2
    ja      .p_l_ok
    movsd   %xmm1, -248(%rbp)
    jmp     .face_next
.p_l_ok:
    
    movsd   -224(%rbp), %xmm2
    ucomisd %xmm0, %xmm2
    ja      .p_r_ok
    movsd   %xmm1, -248(%rbp)
    jmp     .face_next
.p_r_ok:
    
    movsd   .LC_one(%rip), %xmm2
    movsd   %xmm2, -248(%rbp)   # normal flux marker
    
    # Compute HLLC Riemann solver
    # Sound speeds
    movsd   -176(%rbp), %xmm0   # gamma_L
    movsd   -168(%rbp), %xmm1   # p_L
    mulsd   %xmm1, %xmm0
    movsd   -136(%rbp), %xmm1   # rho_L
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -256(%rbp)   # c_L
    
    movsd   -232(%rbp), %xmm0   # gamma_R
    movsd   -224(%rbp), %xmm1   # p_R
    mulsd   %xmm1, %xmm0
    movsd   -192(%rbp), %xmm1   # rho_R
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -264(%rbp)   # c_R
    
    # S_L, S_R
    movsd   -144(%rbp), %xmm0   # u_L
    movsd   -256(%rbp), %xmm1   # c_L
    subsd   %xmm1, %xmm0
    
    movsd   -200(%rbp), %xmm1   # u_R
    movsd   -264(%rbp), %xmm2   # c_R
    subsd   %xmm2, %xmm1
    
    ucomisd %xmm1, %xmm0
    jbe     .sl_use_l
    movsd   %xmm1, %xmm0
.sl_use_l:
    movsd   %xmm0, -272(%rbp)   # S_L
    
    movsd   -144(%rbp), %xmm0   # u_L
    movsd   -256(%rbp), %xmm1   # c_L
    addsd   %xmm1, %xmm0
    
    movsd   -200(%rbp), %xmm1   # u_R
    movsd   -264(%rbp), %xmm2   # c_R
    addsd   %xmm2, %xmm1
    
    ucomisd %xmm0, %xmm1
    jbe     .sr_use_l
    movsd   %xmm1, %xmm0
.sr_use_l:
    movsd   %xmm0, -280(%rbp)   # S_R
    
    # Compute q* (HLLC intermediate state velocity)
    movsd   -192(%rbp), %xmm0   # rho_R
    movsd   -200(%rbp), %xmm1   # u_R
    movsd   -280(%rbp), %xmm2   # S_R
    movsd   -200(%rbp), %xmm3   # u_R
    subsd   %xmm3, %xmm2        # S_R - u_R
    mulsd   %xmm2, %xmm0        # rho_R (S_R - u_R)
    mulsd   %xmm1, %xmm0        # rho_R u_R (S_R - u_R)
    
    movsd   -136(%rbp), %xmm1   # rho_L
    movsd   -144(%rbp), %xmm2   # u_L
    movsd   -272(%rbp), %xmm3   # S_L
    movsd   -144(%rbp), %xmm4   # u_L
    subsd   %xmm4, %xmm3        # S_L - u_L
    mulsd   %xmm3, %xmm1        # rho_L (S_L - u_L)
    mulsd   %xmm2, %xmm1        # rho_L u_L (S_L - u_L)
    
    subsd   %xmm1, %xmm0        # numerator partial
    
    movsd   -168(%rbp), %xmm1   # p_L
    movsd   -224(%rbp), %xmm2   # p_R
    subsd   %xmm2, %xmm1        # p_L - p_R
    addsd   %xmm1, %xmm0        # numerator complete
    
    # Denominator
    movsd   -192(%rbp), %xmm1   # rho_R
    movsd   -280(%rbp), %xmm2   # S_R
    movsd   -200(%rbp), %xmm3   # u_R
    subsd   %xmm3, %xmm2        # S_R - u_R
    mulsd   %xmm2, %xmm1        # rho_R (S_R - u_R)
    
    movsd   -136(%rbp), %xmm2   # rho_L
    movsd   -272(%rbp), %xmm3   # S_L
    movsd   -144(%rbp), %xmm4   # u_L
    subsd   %xmm4, %xmm3        # S_L - u_L
    mulsd   %xmm3, %xmm2        # rho_L (S_L - u_L)
    
    subsd   %xmm2, %xmm1        # denominator
    divsd   %xmm1, %xmm0        # q*
    movsd   %xmm0, -288(%rbp)   # q*
    
    # Check hybrid and shock flags
    mov     -32(%rbp), %rax     # hybrid
    mov     %r9, %rcx           # A
    add     $1, %rcx
    mov     (%r14, %rcx, 8), %rdx  # shock[A+1]
    mov     %r10, %rcx          # B
    add     $1, %rcx
    mov     (%r14, %rcx, 8), %rsi  # shock[B+1]
    
    or      %rdx, %rsi          # shock_A | shock_B
    
    cmp     $0, %rax
    je      .use_hllc
    cmp     $0, %rsi
    je      .use_hllc
    
    # Use hybrid Riemann solver
    movsd   -272(%rbp), %xmm0   # S_L
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    ja      .hybrid_use_fr
    
    # S_L >= 0: use F_L
    call    .compute_fl
    jmp     .riemann_done
    
.hybrid_use_fr:
    movsd   -280(%rbp), %xmm0   # S_R
    ucomisd %xmm0, %xmm1
    jbe     .hybrid_use_fr_only
    
    # S_L < 0 <= S_R: use HLLC average
    call    .compute_hllc_flux
    jmp     .riemann_done
    
.hybrid_use_fr_only:
    # S_R < 0: use F_R
    call    .compute_fr
    jmp     .riemann_done
    
.use_hllc:
    # Standard HLLC
    call    .compute_hllc_flux
    
.riemann_done:
    
    # Check if we had tiny values
    movsd   -248(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je      .add_visc_only
    
    # Add artificial viscosity
    movsd   -64(%rbp), %xmm0    # cvisc
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je      .face_next
    
.add_visc_only:
    # nu = cvisc * max(u_L - u_R, 0)
    movsd   -144(%rbp), %xmm0   # u_L
    movsd   -200(%rbp), %xmm1   # u_R
    subsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    
    movsd   -64(%rbp), %xmm1    # cvisc
    mulsd   %xmm1, %xmm0        # nu
    movsd   %xmm0, -296(%rbp)   # nu
    
    # E^v_L = (1/2) rho_L |u_L|^2 + eps_L
    movsd   -144(%rbp), %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -152(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -160(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   -136(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   -184(%rbp), %xmm0
    movsd   %xmm0, -304(%rbp)   # E^v_L
    
    # E^v_R = (1/2) rho_R |u_R|^2 + eps_R
    movsd   -200(%rbp), %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -208(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -216(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   -192(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   -240(%rbp), %xmm0
    movsd   %xmm0, -312(%rbp)   # E^v_R
    
    # W_L = (rho_L, rho_L u_L, rho_L v_L, rho_L w_L, E^v_L)
    # W_R = (rho_R, rho_R u_R, rho_R v_R, rho_R w_R, E^v_R)
    # flux += nu (W_L - W_R)
    
    movsd   -296(%rbp), %xmm0   # nu
    
    movsd   -136(%rbp), %xmm1   # rho_L
    movsd   -192(%rbp), %xmm2   # rho_R
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   0(%r15), %xmm1
    movsd   %xmm1, 0(%r15)
    
    movsd   -136(%rbp), %xmm1
    movsd   -144(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -192(%rbp), %xmm2
    movsd   -200(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -296(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   8(%r15), %xmm1
    movsd   %xmm1, 8(%r15)
    
    movsd   -136(%rbp), %xmm1
    movsd   -152(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -192(%rbp), %xmm2
    movsd   -208(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -296(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   16(%r15), %xmm1
    movsd   %xmm1, 16(%r15)
    
    movsd   -136(%rbp), %xmm1
    movsd   -160(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -192(%rbp), %xmm2
    movsd   -216(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -296(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   24(%r15), %xmm1
    movsd   %xmm1, 24(%r15)
    
    movsd   -304(%rbp), %xmm1
    movsd   -312(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -296(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   32(%r15), %xmm1
    movsd   %xmm1, 32(%r15)
    
.face_next:
    add     $40, %r15           # flux += 5*8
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

# Helper function: compute F_L flux
.compute_fl:
    movsd   -136(%rbp), %xmm0   # rho_L
    movsd   -144(%rbp), %xmm1   # u_L
    mulsd   %xmm1, %xmm0        # rho_L u_L
    movsd   %xmm0, 0(%r15)
    
    movsd   %xmm0, %xmm2
    mulsd   -144(%rbp), %xmm2
    addsd   -168(%rbp), %xmm2
    movsd   %xmm2, 8(%r15)
    
    movsd   %xmm0, %xmm2
    mulsd   -152(%rbp), %xmm2
    movsd   %xmm2, 16(%r15)
    
    movsd   %xmm0, %xmm2
    mulsd   -160(%rbp), %xmm2
    movsd   %xmm2, 24(%r15)
    
    # E_L = (1/2) rho_L |u_L|^2 + eps_L
    movsd   -144(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -152(%rbp), %xmm3
    movsd   %xmm3, %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    movsd   -160(%rbp), %xmm3
    movsd   %xmm3, %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   .LC_half(%rip), %xmm2
    movsd   -136(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   -184(%rbp), %xmm2
    
    addsd   -168(%rbp), %xmm2
    mulsd   -144(%rbp), %xmm2
    movsd   %xmm2, 32(%r15)
    ret

# Helper function: compute F_R flux
.compute_fr:
    movsd   -192(%rbp), %xmm0   # rho_R
    movsd   -200(%rbp), %xmm1   # u_R
    mulsd   %xmm1, %xmm0        # rho_R u_R
    movsd   %xmm0, 0(%r15)
    
    movsd   %xmm0, %xmm2
    mulsd   -200(%rbp), %xmm2
    addsd   -224(%rbp), %xmm2
    movsd   %xmm2, 8(%r15)
    
    movsd   %xmm0, %xmm2
    mulsd   -208(%rbp), %xmm2
    movsd   %xmm2, 16(%r15)
    
    movsd   %xmm0, %xmm2
    mulsd   -216(%rbp), %xmm2
    movsd   %xmm2, 24(%r15)
    
    movsd   -200(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -208(%rbp), %xmm3
    movsd   %xmm3, %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    movsd   -216(%rbp), %xmm3
    movsd   %xmm3, %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   .LC_half(%rip), %xmm2
    movsd   -192(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   -240(%rbp), %xmm2
    
    addsd   -224(%rbp), %xmm2
    mulsd   -200(%rbp), %xmm2
    movsd   %xmm2, 32(%r15)
    ret

# Helper function: compute HLLC flux
.compute_hllc_flux:
    # This is a simplified HLLC - needs full implementation
    # For now use average of F_L and F_R weighted by S speeds
    
    movsd   -272(%rbp), %xmm0   # S_L
    movsd   -280(%rbp), %xmm1   # S_R
    
    xorpd   %xmm2, %xmm2
    ucomisd %xmm0, %xmm2
    jbe     .hllc_sl_neg
    
    # S_L >= 0: F_L
    call    .compute_fl
    ret
    
.hllc_sl_neg:
    ucomisd %xmm1, %xmm2
    jae     .hllc_sr_neg
    
    # S_L < 0 < S_R: compute HLLC intermediate
    # F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    
    push    %rax
    push    %rcx
    
    # Compute F_L fluxes
    movsd   -136(%rbp), %xmm0   # rho_L
    movsd   -144(%rbp), %xmm1   # u_L
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -320(%rbp)   # F_L[0]
    
    movsd   %xmm0, %xmm2
    mulsd   -144(%rbp), %xmm2
    addsd   -168(%rbp), %xmm2
    movsd   %xmm2, -328(%rbp)   # F_L[1]
    
    movsd   %xmm0, %xmm2
    mulsd   -152(%rbp), %xmm2
    movsd   %xmm2, -336(%rbp)   # F_L[2]
    
    movsd   %xmm0, %xmm2
    mulsd   -160(%rbp), %xmm2
    movsd   %xmm2, -344(%rbp)   # F_L[3]
    
    movsd   -144(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -152(%rbp), %xmm3
    movsd   %xmm3, %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    movsd   -160(%rbp), %xmm3
    movsd   %xmm3, %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   .LC_half(%rip), %xmm2
    movsd   -136(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   -184(%rbp), %xmm2
    
    addsd   -168(%rbp), %xmm2
    mulsd   -144(%rbp), %xmm2
    movsd   %xmm2, -352(%rbp)   # F_L[4]
    
    # Compute F_R fluxes
    movsd   -192(%rbp), %xmm0
    movsd   -200(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -360(%rbp)   # F_R[0]
    
    movsd   %xmm0, %xmm2
    mulsd   -200(%rbp), %xmm2
    addsd   -224(%rbp), %xmm2
    movsd   %xmm2, -368(%rbp)   # F_R[1]
    
    movsd   %xmm0, %xmm2
    mulsd   -208(%rbp), %xmm2
    movsd   %xmm2, -376(%rbp)   # F_R[2]
    
    movsd   %xmm0, %xmm2
    mulsd   -216(%rbp), %xmm2
    movsd   %xmm2, -384(%rbp)   # F_R[3]
    
    movsd   -200(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -208(%rbp), %xmm3
    movsd   %xmm3, %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    movsd   -216(%rbp), %xmm3
    movsd   %xmm3, %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   .LC_half(%rip), %xmm2
    movsd   -192(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   -240(%rbp), %xmm2
    
    addsd   -224(%rbp), %xmm2
    mulsd   -200(%rbp), %xmm2
    movsd   %xmm2, -392(%rbp)   # F_R[4]
    
    movsd   -280(%rbp), %xmm0   # S_R
    movsd   -272(%rbp), %xmm1   # S_L
    subsd   %xmm1, %xmm0        # S_R - S_L
    
    # Component 0 (mass)
    movsd   -280(%rbp), %xmm1   # S_R
    movsd   -320(%rbp), %xmm2   # F_L[0]
    mulsd   %xmm2, %xmm1
    
    movsd   -272(%rbp), %xmm2   # S_L
    movsd   -360(%rbp), %xmm3   # F_R[0]
    mulsd   %xmm3, %xmm2
    
    subsd   %xmm2, %xmm1
    
    movsd   -280(%rbp), %xmm2   # S_R
    movsd   -272(%rbp), %xmm3   # S_L
    mulsd   %xmm3, %xmm2
    
    movsd   -192(%rbp), %xmm3
    movsd   -136(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm3, %xmm2
    
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r15)
    
    # Components 1-4 (simplified average)
    movsd   -328(%rbp), %xmm1
    movsd   -368(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   %xmm1, 8(%r15)
    
    movsd   -336(%rbp), %xmm1
    movsd   -376(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   %xmm1, 16(%r15)
    
    movsd   -344(%rbp), %xmm1
    movsd   -384(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   %xmm1, 24(%r15)
    
    movsd   -352(%rbp), %xmm1
    movsd   -392(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   %xmm1, 32(%r15)
    
    pop     %rcx
    pop     %rax
    ret
    
.hllc_sr_neg:
    # S_R < 0: F_R
    call    .compute_fr
    ret

.data
.LC_half:   .double 0.5
.LC_one:    .double 1.0
