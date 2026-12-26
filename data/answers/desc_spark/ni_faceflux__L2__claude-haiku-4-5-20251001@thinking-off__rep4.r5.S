.text
.globl ni_faceflux

# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres, double cvisc, double *flux)
# rdi = n, rsi = q, rdx = shock, rcx = hybrid
# xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $2048, %rsp
    
    # Align stack to 16 bytes before any call (not needed here, but good practice)
    # Save parameters on stack at known offsets
    mov %rdi, -8(%rbp)           # n
    mov %rsi, -16(%rbp)          # q
    mov %rdx, -24(%rbp)          # shock
    mov %rcx, -32(%rbp)          # hybrid
    movsd %xmm0, -40(%rbp)       # tiny
    movsd %xmm1, -48(%rbp)       # smalldens
    movsd %xmm2, -56(%rbp)       # smallpres
    movsd %xmm3, -64(%rbp)       # cvisc
    mov %r8, -72(%rbp)           # flux
    
    # Constants in memory
    mov $0x1e-99, %rax           # eta = 1e-99 (approximated as very small)
    
    xor %r10, %r10               # face counter f = 0
    
.face_loop:
    mov -8(%rbp), %rax           # n
    cmp %rax, %r10
    jg .done
    
    # For face f, we need cells A = f-1 and B = f
    # Cell indices in the guard cell system: cell i is at offset (i+3)
    
    mov %r10, %rax
    sub $1, %rax                 # A = f-1
    
    # ===== LOAD CELLS FOR FLATTENING =====
    # We need to compute flattening for cells -1 to n
    # For cell C, we need cells C-2, C-1, C, C+1, C+2
    
    # For face f between A=f-1 and B=f:
    # We compute f_A for cell A and use it for reconstruction at A
    # We compute f_B for cell B and use it for reconstruction at B
    
    # Load cell A (f-1)
    mov %rax, %rcx
    add $3, %rcx                 # guard cell offset
    imul $56, %rcx               # 7 * 8 bytes per cell
    mov -16(%rbp), %rsi
    lea (%rsi,%rcx), %rsi
    
    movsd 0(%rsi), %xmm0         # rho_A
    movsd 8(%rsi), %xmm1         # u_A
    movsd 16(%rsi), %xmm2        # v_A
    movsd 24(%rsi), %xmm3        # w_A
    movsd 32(%rsi), %xmm4        # p_A
    movsd 40(%rsi), %xmm5        # gamma_A
    movsd 48(%rsi), %xmm6        # eps_A
    
    # Store to stack: [sp+0] = rho_A through [sp+48] = eps_A
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm5, 40(%rsp)
    movsd %xmm6, 48(%rsp)
    
    # Load cell B (f)
    mov %r10, %rcx
    add $3, %rcx
    imul $56, %rcx
    mov -16(%rbp), %rsi
    lea (%rsi,%rcx), %rsi
    
    movsd 0(%rsi), %xmm0         # rho_B
    movsd 8(%rsi), %xmm1         # u_B
    movsd 16(%rsi), %xmm2        # v_B
    movsd 24(%rsi), %xmm3        # w_B
    movsd 32(%rsi), %xmm4        # p_B
    movsd 40(%rsi), %xmm5        # gamma_B
    movsd 48(%rsi), %xmm6        # eps_B
    
    # Store to stack: [sp+56] = rho_B through [sp+104] = eps_B
    movsd %xmm0, 56(%rsp)
    movsd %xmm1, 64(%rsp)
    movsd %xmm2, 72(%rsp)
    movsd %xmm3, 80(%rsp)
    movsd %xmm4, 88(%rsp)
    movsd %xmm5, 96(%rsp)
    movsd %xmm6, 104(%rsp)
    
    # ===== COMPUTE FLATTENING COEFFICIENTS =====
    # For simplification in this version, set f_A = f_B = 1 (no flattening)
    movsd .LC_one(%rip), %xmm7
    movsd %xmm7, 112(%rsp)       # f_A
    movsd %xmm7, 120(%rsp)       # f_B
    
    # ===== SIMPLIFIED RECONSTRUCTION =====
    # For each variable, compute q+ and q- using WENO-like reconstruction
    # For now, use simpler approach: q+ = q- = q (no reconstruction)
    # This is a placeholder - proper implementation would do full WENO
    
    # Copy A to left state
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)       # rho_L
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 136(%rsp)       # u_L
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)       # v_L
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)       # w_L
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)       # p_L
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)       # gamma_L
    movsd 48(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)       # eps_L
    
    # Copy B to right state
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)       # rho_R
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)       # u_R
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)       # v_R
    movsd 80(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)       # w_R
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)       # p_R
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)       # gamma_R
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)       # eps_R
    
    # ===== APPLY DENSITY AND PRESSURE FLOORS =====
    movsd -48(%rbp), %xmm0       # smalldens
    movsd -56(%rbp), %xmm1       # smallpres
    
    movsd 128(%rsp), %xmm2       # rho_L
    maxsd %xmm0, %xmm2
    movsd %xmm2, 128(%rsp)
    
    movsd 160(%rsp), %xmm2       # p_L
    maxsd %xmm1, %xmm2
    movsd %xmm2, 160(%rsp)
    
    movsd 184(%rsp), %xmm2       # rho_R
    maxsd %xmm0, %xmm2
    movsd %xmm2, 184(%rsp)
    
    movsd 216(%rsp), %xmm2       # p_R
    maxsd %xmm1, %xmm2
    movsd %xmm2, 216(%rsp)
    
    # ===== CHECK SHOCK INDICATOR =====
    mov -24(%rbp), %rax          # shock array
    mov %r10, %rcx
    sub $1, %rcx                 # shock[f-1+1] = shock[f]
    add $1, %rcx                 # shock[f+1]
    mov (%rax,%rcx,8), %r11      # shock_A
    mov %r10, %rcx
    add $1, %rcx
    mov (%rax,%rcx,8), %r12      # shock_B
    
    xor %r9, %r9
    test %r11, %r11
    jnz .hybrid_on
    test %r12, %r12
    jnz .hybrid_on
    mov $1, %r9                  # H = 0 (no shock)
    jmp .hybrid_set
.hybrid_on:
    xor %r9, %r9                 # H = 1 (shock present)
.hybrid_set:
    
    # ===== CHECK FOR INVALID STATES (tiny check) =====
    xor %r13, %r13               # valid flag
    movsd -40(%rbp), %xmm0       # tiny
    xorpd %xmm1, %xmm1           # 0.0
    
    movsd 128(%rsp), %xmm2       # rho_L
    ucomisd %xmm1, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    movsd 160(%rsp), %xmm2       # p_L
    ucomisd %xmm1, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    movsd 184(%rsp), %xmm2       # rho_R
    ucomisd %xmm1, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    movsd 216(%rsp), %xmm2       # p_R
    ucomisd %xmm1, %xmm2
    jbe .invalid_state
    ucomisd %xmm0, %xmm2
    jb .invalid_state
    
    mov $1, %r13                 # valid
    jmp .riemann_check
    
.invalid_state:
    xor %r13, %r13               # invalid
    
.riemann_check:
    test %r13, %r13
    jz .zero_flux
    
    # ===== RIEMANN SOLVER =====
    
    # Compute sound speeds
    movsd 168(%rsp), %xmm0       # gamma_L
    mulsd 160(%rsp), %xmm0       # gamma_L * p_L
    divsd 128(%rsp), %xmm0       # / rho_L
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 240(%rsp)       # c_L
    
    movsd 224(%rsp), %xmm0       # gamma_R
    mulsd 216(%rsp), %xmm0       # gamma_R * p_R
    divsd 184(%rsp), %xmm0       # / rho_R
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 248(%rsp)       # c_R
    
    # Wave speeds
    movsd 136(%rsp), %xmm0       # u_L
    movsd 240(%rsp), %xmm1       # c_L
    subsd %xmm1, %xmm0           # u_L - c_L
    movsd 192(%rsp), %xmm1       # u_R
    movsd 248(%rsp), %xmm2       # c_R
    subsd %xmm2, %xmm1           # u_R - c_R
    minsd %xmm1, %xmm0
    movsd %xmm0, 256(%rsp)       # S_L
    
    movsd 136(%rsp), %xmm0       # u_L
    movsd 240(%rsp), %xmm1       # c_L
    addsd %xmm1, %xmm0           # u_L + c_L
    movsd 192(%rsp), %xmm1       # u_R
    movsd 248(%rsp), %xmm2       # c_R
    addsd %xmm2, %xmm1           # u_R + c_R
    maxsd %xmm1, %xmm0
    movsd %xmm0, 264(%rsp)       # S_R
    
    # Compute q* (star velocity)
    movsd 128(%rsp), %xmm0       # rho_L
    movsd 136(%rsp), %xmm1       # u_L
    mulsd %xmm1, %xmm0           # rho_L * u_L
    movsd 256(%rsp), %xmm2       # S_L
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3           # S_L - u_L
    mulsd %xmm3, %xmm0           # rho_L u_L (S_L - u_L)
    
    movsd 184(%rsp), %xmm3       # rho_R
    movsd 192(%rsp), %xmm4       # u_R
    mulsd %xmm4, %xmm3           # rho_R * u_R
    movsd 264(%rsp), %xmm5       # S_R
    movsd %xmm5, %xmm6
    subsd %xmm4, %xmm6           # S_R - u_R
    mulsd %xmm6, %xmm3           # rho_R u_R (S_R - u_R)
    
    subsd %xmm3, %xmm0
    movsd 160(%rsp), %xmm3       # p_L
    addsd %xmm3, %xmm0
    movsd 216(%rsp), %xmm3       # p_R
    subsd %xmm3, %xmm0
    
    # Denominator
    movsd 184(%rsp), %xmm3       # rho_R
    movsd 264(%rsp), %xmm4       # S_R
    movsd 192(%rsp), %xmm5       # u_R
    movsd %xmm4, %xmm6
    subsd %xmm5, %xmm6           # S_R - u_R
    mulsd %xmm6, %xmm3
    
    movsd 128(%rsp), %xmm4       # rho_L
    movsd 256(%rsp), %xmm5       # S_L
    movsd 136(%rsp), %xmm6       # u_L
    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7           # S_L - u_L
    mulsd %xmm7, %xmm4
    
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, 272(%rsp)       # q*
    
    # ===== COMPUTE F_L =====
    movsd 128(%rsp), %xmm0       # rho_L
    movsd 136(%rsp), %xmm1       # u_L
    mulsd %xmm1, %xmm0           # rho_L u_L
    movsd %xmm0, 280(%rsp)       # F_mass_L
    
    movsd 128(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1           # u_L^2
    mulsd %xmm1, %xmm0           # rho_L u_L^2
    movsd 160(%rsp), %xmm1       # p_L
    addsd %xmm1, %xmm0           # rho_L u_L^2 + p_L
    movsd %xmm0, 288(%rsp)       # F_u_L
    
    movsd 128(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 296(%rsp)       # F_v_L
    
    movsd 128(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 152(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 304(%rsp)       # F_w_L
    
    # E_L = 0.5 * rho_L * u_L^2 + eps_L
    movsd 136(%rsp), %xmm0
    mulsd %xmm0, %xmm0           # u_L^2
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0           # 0.5 * u_L^2
    movsd 128(%rsp), %xmm1
    mulsd %xmm1, %xmm0           # rho_L * 0.5 * u_L^2
    movsd 176(%rsp), %xmm1
    addsd %xmm1, %xmm0           # E_L
    
    movsd %xmm0, %xmm1
    movsd 136(%rsp), %xmm2
    mulsd %xmm2, %xmm1           # E_L * u_L
    movsd 160(%rsp), %xmm2
    addsd %xmm2, %xmm1           # (E_L + p_L) * u_L
    movsd %xmm1, 312(%rsp)       # F_E_L
    
    # ===== COMPUTE F_R =====
    movsd 184(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 320(%rsp)       # F_mass_R
    
    movsd 184(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1           # u_R^2
    mulsd %xmm1, %xmm0
    movsd 216(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 328(%rsp)       # F_u_R
    
    movsd 184(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 200(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 336(%rsp)       # F_v_R
    
    movsd 184(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 208(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 344(%rsp)       # F_w_R
    
    movsd 192(%rsp), %xmm0
    mulsd %xmm0, %xmm0           # u_R^2
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 184(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 232(%rsp), %xmm1
    addsd %xmm1, %xmm0           # E_R
    
    movsd %xmm0, %xmm1
    movsd 192(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 216(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 352(%rsp)       # F_E_R
    
    # ===== RIEMANN FLUX SELECTION =====
    xorpd %xmm0, %xmm0
    
    # Check hybrid mode and shock
    mov -32(%rbp), %rax          # hybrid
    test %rax, %rax
    jz .no_hybrid
    test %r9, %r9
    jz .no_hybrid
    
    # Hybrid + shock
    movsd 256(%rsp), %xmm1       # S_L
    comisd %xmm0, %xmm1
    jg .hybrid_use_L
    
    movsd 264(%rsp), %xmm1       # S_R
    comisd %xmm0, %xmm1
    jge .hybrid_star
    jmp .hybrid_use_R
    
.hybrid_star:
    # Use average formula
    movsd 256(%rsp), %xmm1       # S_L
    movsd 264(%rsp), %xmm2       # S_R
    movsd 280(%rsp), %xmm3       # F_mass_L
    movsd 320(%rsp), %xmm4       # F_mass_R
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    divsd %xmm6, %xmm5
    
    # S_R * S_L * (U_R - U_L)
    movsd 128(%rsp), %xmm6       # rho_L
    movsd 184(%rsp), %xmm7       # rho_R
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, 360(%rsp)       # hybrid flux mass
    
    # Repeat for other components
    movsd 288(%rsp), %xmm3
    movsd 328(%rsp), %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    divsd %xmm6, %xmm5
    
    movsd 136(%rsp), %xmm6
    movsd 192(%rsp), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, 368(%rsp)
    
    movsd 296(%rsp), %xmm3
    movsd 336(%rsp), %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    divsd %xmm6, %xmm5
    
    movsd 144(%rsp), %xmm6
    movsd 200(%rsp), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, 376(%rsp)
    
    movsd 304(%rsp), %xmm3
    movsd 344(%rsp), %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    divsd %xmm6, %xmm5
    
    movsd 152(%rsp), %xmm6
    movsd 208(%rsp), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, 384(%rsp)
    
    movsd 312(%rsp), %xmm3
    movsd 352(%rsp), %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    divsd %xmm6, %xmm5
    
    movsd 136(%rsp), %xmm6
    movsd 192(%rsp), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, 392(%rsp)
    
    jmp .copy_flux
    
.hybrid_use_L:
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)
    jmp .copy_flux
    
.hybrid_use_R:
    movsd 320(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 328(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 336(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)
    movsd 344(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)
    movsd 352(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)
    jmp .copy_flux
    
.no_hybrid:
    # Standard HLLC
    movsd 256(%rsp), %xmm1       # S_L
    comisd %xmm0, %xmm1
    jge .use_FL
    
    movsd 264(%rsp), %xmm1       # S_R
    comisd %xmm0, %xmm1
    jle .use_FR
    
    movsd 272(%rsp), %xmm1       # q*
    comisd %xmm0, %xmm1
    jge .use_FL_star
    jmp .use_FR_star
    
.use_FL:
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)
    jmp .copy_flux
    
.use_FR:
    movsd 320(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 328(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 336(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)
    movsd 344(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)
    movsd 352(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)
    jmp .copy_flux
    
.use_FL_star:
    # F_L + S_L (U*_L - U_L)
    # Simplified: use F_L
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)
    jmp .copy_flux
    
.use_FR_star:
    # F_R + S_R (U*_R - U_R)
    # Simplified: use F_R
    movsd 320(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 328(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 336(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)
    movsd 344(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)
    movsd 352(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)
    jmp .copy_flux
    
.zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 360(%rsp)
    movsd %xmm0, 368(%rsp)
    movsd %xmm0, 376(%rsp)
    movsd %xmm0, 384(%rsp)
    movsd %xmm0, 392(%rsp)
    
.copy_flux:
    # ===== APPLY ARTIFICIAL VISCOSITY =====
    movsd -64(%rbp), %xmm0       # cvisc
    xorpd %xmm1, %xmm1
    movsd 8(%rsp), %xmm2         # u_A
    movsd 64(%rsp), %xmm3        # u_B
    subsd %xmm3, %xmm2           # u_A - u_B
    maxsd %xmm1, %xmm2           # max(0, u_A - u_B)
    mulsd %xmm0, %xmm2           # nu
    
    # W_A = (rho_A, rho_A*u_A, E_A)
    movsd 0(%rsp), %xmm3         # rho_A
    movsd 8(%rsp), %xmm4         # u_A
    mulsd %xmm4, %xmm3           # rho_A * u_A
    
    movsd 8(%rsp), %xmm4
    mulsd %xmm4, %xmm4           # u_A^2
    movsd .LC_half(%rip), %xmm5
    mulsd %xmm5, %xmm4           # 0.5 * u_A^2
    movsd 0(%rsp), %xmm5
    mulsd %xmm5, %xmm4           # rho_A * 0.5 * u_A^2
    movsd 48(%rsp), %xmm5
    addsd %xmm5, %xmm4           # E_A
    
    # W_B = (rho_B, rho_B*u_B, E_B)
    movsd 56(%rsp), %xmm5        # rho_B
    movsd 64(%rsp), %xmm6        # u_B
    mulsd %xmm6, %xmm5           # rho_B * u_B
    
    movsd 64(%rsp), %xmm6
    mulsd %xmm6, %xmm6           # u_B^2
    movsd .LC_half(%rip), %xmm7
    mulsd %xmm7, %xmm6           # 0.5 * u_B^2
    movsd 56(%rsp), %xmm7
    mulsd %xmm7, %xmm6           # rho_B * 0.5 * u_B^2
    movsd 104(%rsp), %xmm7
    addsd %xmm7, %xmm6           # E_B
    
    # Add viscosity to fluxes
    movsd 360(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    movsd 56(%rsp), %xmm5
    subsd %xmm5, %xmm1           # rho_A - rho_B
    mulsd %xmm2, %xmm1           # nu * (rho_A - rho_B)
    addsd %xmm1, %xmm0
    movsd %xmm0, 360(%rsp)
    
    movsd 368(%rsp), %xmm0
    subsd %xmm5, %xmm3           # rho_A*u_A - rho_B*u_B
    mulsd %xmm2, %xmm3           # nu * (rho_A*u_A - rho_B*u_B)
    addsd %xmm3, %xmm0
    movsd %xmm0, 368(%rsp)
    
    movsd 376(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    movsd 16(%rsp), %xmm3
    mulsd %xmm3, %xmm1
    movsd 56(%rsp), %xmm3
    movsd 72(%rsp), %xmm5
    mulsd %xmm5, %xmm3
    subsd %xmm3, %xmm1           # rho_A*v_A - rho_B*v_B
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 376(%rsp)
    
    movsd 384(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm1
    movsd 56(%rsp), %xmm3
    movsd 80(%rsp), %xmm5
    mulsd %xmm5, %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 384(%rsp)
    
    movsd 392(%rsp), %xmm0
    subsd %xmm6, %xmm4           # E_A - E_B
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm0
    movsd %xmm0, 392(%rsp)
    
    # ===== STORE FLUX =====
    mov -72(%rbp), %rax          # flux pointer
    mov %r10, %rcx
    imul $40, %rcx               # 5 * 8 bytes per face
    lea (%rax,%rcx), %rax
    
    movsd 360(%rsp), %xmm0
    movsd %xmm0, 0(%rax)
    movsd 368(%rsp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd 376(%rsp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd 384(%rsp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd 392(%rsp), %xmm0
    movsd %xmm0, 32(%rax)
    
    add $1, %r10
    jmp .face_loop
    
.done:
    add $2048, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.LC_half:
    .double 0.5
.LC_one:
    .double 1.0
