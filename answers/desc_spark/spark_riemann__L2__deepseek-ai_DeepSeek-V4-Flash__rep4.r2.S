    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $512, %rsp

    # Arguments:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock
    # r8 = hybrid, r9 = tiny (passed in xmm0)
    
    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # qm
    mov     %rdx, %r14          # qp
    mov     %rcx, %r15          # shock
    mov     %r8, %rbx           # hybrid (zero-extended)
    
    # store tiny
    movsd   %xmm0, -512(%rbp)
    
    # flux pointer from stack: 16(%rbp)
    mov     16(%rbp), %rax
    mov     %rax, -504(%rbp)
    
    xor     %r10, %r10          # face counter f = 0
    
.face_loop:
    cmp     %r12, %r10
    jge     .done
    
    # Compute pointers:
    # Left state (cell f-1): qp[7*f]
    mov     %r10, %rax
    imul    $7, %rax, %rax
    lea     (%r14,%rax,8), %r11 # r11 = &qp[7*f]
    
    # Right state (cell f): qm[7*(f+1)]
    mov     %r10, %rax
    inc     %rax
    imul    $7, %rax, %rax
    lea     (%r13,%rax,8), %rsi # rsi = &qm[7*(f+1)]
    
    # Load left state
    movsd   (%r11), %xmm0        # rho_L
    movsd   8(%r11), %xmm1       # u_L
    movsd   16(%r11), %xmm2      # v_L
    movsd   24(%r11), %xmm3      # w_L
    movsd   32(%r11), %xmm4      # p_L
    movsd   40(%r11), %xmm5      # gamma_L
    movsd   48(%r11), %xmm6      # eps_L
    
    # Load right state
    movsd   (%rsi), %xmm7        # rho_R
    movsd   8(%rsi), %xmm8       # u_R
    movsd   16(%rsi), %xmm9      # v_R
    movsd   24(%rsi), %xmm10     # w_R
    movsd   32(%rsi), %xmm11     # p_R
    movsd   40(%rsi), %xmm12     # gamma_R
    movsd   48(%rsi), %xmm13     # eps_R
    
    # Check positivity: rho_L > tiny && p_L > tiny && rho_R > tiny && p_R > tiny
    movsd   -512(%rbp), %xmm14   # tiny
    ucomisd %xmm14, %xmm0
    jbe     .zero_flux
    ucomisd %xmm14, %xmm4
    jbe     .zero_flux
    ucomisd %xmm14, %xmm7
    jbe     .zero_flux
    ucomisd %xmm14, %xmm11
    jbe     .zero_flux
    
    # --- Compute sound speeds ---
    # a_L^2 = gamma_L * p_L / rho_L
    mulsd   %xmm4, %xmm5         # gamma_L * p_L
    divsd   %xmm0, %xmm5         # a2_L
    sqrtsd  %xmm5, %xmm14        # c_L
    
    # a_R^2 = gamma_R * p_R / rho_R
    mulsd   %xmm11, %xmm12       # gamma_R * p_R
    divsd   %xmm7, %xmm12        # a2_R
    sqrtsd  %xmm12, %xmm15       # c_R
    
    # Compute S_L = min(u_L - c_L, u_R - c_R)
    movsd   8(%r11), %xmm0       # u_L
    subsd   %xmm14, %xmm0        # u_L - c_L
    movsd   8(%rsi), %xmm1       # u_R
    subsd   %xmm15, %xmm1        # u_R - c_R
    minsd   %xmm1, %xmm0         # S_L
    movsd   %xmm0, -496(%rbp)    # store S_L
    
    # Compute S_R = max(u_L + c_L, u_R + c_R)
    movsd   8(%r11), %xmm0       # u_L
    addsd   %xmm14, %xmm0        # u_L + c_L
    movsd   8(%rsi), %xmm1       # u_R
    addsd   %xmm15, %xmm1        # u_R + c_R
    maxsd   %xmm1, %xmm0         # S_R
    movsd   %xmm0, -488(%rbp)    # store S_R
    
    # --- Compute E_L, E_R ---
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L
    movsd   8(%r11), %xmm0
    mulsd   %xmm0, %xmm0         # u^2
    movsd   16(%r11), %xmm1
    mulsd   %xmm1, %xmm1         # v^2
    addsd   %xmm1, %xmm0
    movsd   24(%r11), %xmm1
    mulsd   %xmm1, %xmm1         # w^2
    addsd   %xmm1, %xmm0         # sum squares
    mulsd   (%r11), %xmm0        # rho_L * sum
    movsd   .half(%rip), %xmm1
    mulsd   %xmm1, %xmm0         # 0.5 * rho * sum
    addsd   48(%r11), %xmm0      # + eps_L
    movsd   %xmm0, -480(%rbp)    # E_L
    
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R
    movsd   8(%rsi), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   (%rsi), %xmm0
    movsd   .half(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   48(%rsi), %xmm0
    movsd   %xmm0, -472(%rbp)    # E_R
    
    # --- Compute q* and p* for HLLC ---
    # q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    movsd   -496(%rbp), %xmm0    # S_L
    movsd   -488(%rbp), %xmm1    # S_R
    
    # rho_L*(S_L-u_L)
    movsd   8(%r11), %xmm2       # u_L
    subsd   %xmm2, %xmm0         # S_L - u_L
    mulsd   (%r11), %xmm0        # rho_L*(S_L-u_L)
    movsd   %xmm0, -464(%rbp)    # store A_L = rho_L*(S_L-u_L)
    
    # rho_R*(S_R-u_R)
    movsd   8(%rsi), %xmm2       # u_R
    subsd   %xmm2, %xmm1         # S_R - u_R
    mulsd   (%rsi), %xmm1        # rho_R*(S_R-u_R)
    movsd   %xmm1, -456(%rbp)    # store A_R = rho_R*(S_R-u_R)
    
    # denominator = A_R - A_L
    movsd   -456(%rbp), %xmm2
    subsd   -464(%rbp), %xmm2    # denom
    movsd   %xmm2, -448(%rbp)
    
    # numerator = rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R
    movsd   -456(%rbp), %xmm3
    mulsd   8(%rsi), %xmm3       # A_R * u_R
    movsd   -464(%rbp), %xmm4
    mulsd   8(%r11), %xmm4       # A_L * u_L
    subsd   %xmm4, %xmm3
    addsd   32(%r11), %xmm3      # + p_L
    subsd   32(%rsi), %xmm3      # - p_R
    divsd   -448(%rbp), %xmm3    # q*
    movsd   %xmm3, -440(%rbp)    # store q*
    
    # p* = rho_L*(S_L-u_L)*(q* - u_L) + p_L
    movsd   -464(%rbp), %xmm4
    movsd   8(%r11), %xmm5       # u_L
    movsd   -440(%rbp), %xmm6
    subsd   %xmm5, %xmm6         # q* - u_L
    mulsd   %xmm4, %xmm6
    addsd   32(%r11), %xmm6      # + p_L
    movsd   %xmm6, -432(%rbp)    # store p*
    
    # Store N_L = S_L - u_L and N_R = S_R - u_R
    movsd   -496(%rbp), %xmm0
    subsd   8(%r11), %xmm0       # N_L
    movsd   %xmm0, -424(%rbp)
    movsd   -488(%rbp), %xmm0
    subsd   8(%rsi), %xmm0       # N_R
    movsd   %xmm0, -416(%rbp)
    
    # Determine HLLE vs HLLC
    # HLLE if hybrid != 0 AND (shock[f] != 0 OR shock[f+1] != 0)
    test    %rbx, %rbx
    jz      .use_hllc            # hybrid == 0 -> HLLC
    
    # hybrid != 0: check shock flags
    mov     %r10, %rax
    mov     (%r15,%rax,8), %rcx  # shock[f]
    mov     %r10, %rax
    inc     %rax
    mov     (%r15,%rax,8), %rdx  # shock[f+1]
    or      %rdx, %rcx
    test    %rcx, %rcx
    jnz     .use_hlle
    
    jmp     .use_hllc
    
.use_hlle:
    # --- HLLE flux ---
    # Check edge cases
    movsd   -496(%rbp), %xmm0    # S_L
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .flux_left           # S_L > 0 -> F_L
    
    movsd   -488(%rbp), %xmm0    # S_R
    ucomisd %xmm1, %xmm0
    jb      .flux_right          # S_R < 0 -> F_R
    
    # Compute F_L, F_R, U_L, U_R components
    # F_L
    movsd   (%r11), %xmm0        # rho_L
    movsd   8(%r11), %xmm1       # u_L
    movsd   16(%r11), %xmm2      # v_L
    movsd   24(%r11), %xmm3      # w_L
    movsd   32(%r11), %xmm4      # p_L
    
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -400(%rbp)    # F_L_mass
    
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, -392(%rbp)    # F_L_mx
    
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, -384(%rbp)    # F_L_my
    
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, -376(%rbp)    # F_L_mz
    
    movsd   -480(%rbp), %xmm6    # E_L
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -368(%rbp)    # F_L_E
    
    # F_R
    movsd   (%rsi), %xmm0        # rho_R
    movsd   8(%rsi), %xmm1       # u_R
    movsd   16(%rsi), %xmm2      # v_R
    movsd   24(%rsi), %xmm3      # w_R
    movsd   32(%rsi), %xmm4      # p_R
    
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -360(%rbp)    # F_R_mass
    
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, -352(%rbp)    # F_R_mx
    
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, -344(%rbp)    # F_R_my
    
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, -336(%rbp)    # F_R_mz
    
    movsd   -472(%rbp), %xmm6    # E_R
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -328(%rbp)    # F_R_E
    
    # U_L
    movsd   (%r11), %xmm0        # rho_L
    movsd   %xmm0, -320(%rbp)
    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    movsd   %xmm0, -312(%rbp)
    movsd   (%r11), %xmm0
    mulsd   16(%r11), %xmm0
    movsd   %xmm0, -304(%rbp)
    movsd   (%r11), %xmm0
    mulsd   24(%r11), %xmm0
    movsd   %xmm0, -296(%rbp)
    movsd   -480(%rbp), %xmm0
    movsd   %xmm0, -288(%rbp)
    
    # U_R
    movsd   (%rsi), %xmm0        # rho_R
    movsd   %xmm0, -280(%rbp)
    movsd   (%rsi), %xmm0
    mulsd   8(%rsi), %xmm0
    movsd   %xmm0, -272(%rbp)
    movsd   (%rsi), %xmm0
    mulsd   16(%rsi), %xmm0
    movsd   %xmm0, -264(%rbp)
    movsd   (%rsi), %xmm0
    mulsd   24(%rsi), %xmm0
    movsd   %xmm0, -256(%rbp)
    movsd   -472(%rbp), %xmm0
    movsd   %xmm0, -248(%rbp)
    
    # Compute HLLE flux
    movsd   -496(%rbp), %xmm0    # S_L
    movsd   -488(%rbp), %xmm1    # S_R
    movsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2         # S_R - S_L
    
    xor     %ecx, %ecx
.hlle_loop:
    movsd   -400(%rbp,%rcx,8), %xmm3   # F_L
    mulsd   %xmm1, %xmm3               # S_R * F_L
    movsd   -360(%rbp,%rcx,8), %xmm4   # F_R
    mulsd   %xmm0, %xmm4               # S_L * F_R
    subsd   %xmm4, %xmm3               # S_R*F_L - S_L*F_R
    
    movsd   -280(%rbp,%rcx,8), %xmm4   # U_R
    subsd   -320(%rbp,%rcx,8), %xmm4   # U_R - U_L
    mulsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm4               # S_R*S_L*(U_R-U_L)
    addsd   %xmm4, %xmm3               # numerator
    
    divsd   %xmm2, %xmm3               # / (S_R-S_L)
    
    mov     -504(%rbp), %rax
    mov     %r10, %rdx
    imul    $5, %rdx, %rdx
    add     %rcx, %rdx
    movsd   %xmm3, (%rax,%rdx,8)
    
    inc     %ecx
    cmp     $5, %ecx
    jl      .hlle_loop
    
    jmp     .face_done
    
.use_hllc:
    # --- HLLC flux ---
    # Check edge cases
    movsd   -496(%rbp), %xmm0    # S_L
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .flux_left           # S_L >= 0 -> F_L
    
    # S_L < 0
    movsd   -440(%rbp), %xmm0    # q*
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .hllc_star_L         # q* >= 0 -> use U*_L
    
    # S_L < 0, q* < 0
    movsd   -488(%rbp), %xmm0    # S_R
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .hllc_star_R         # S_R >= 0 -> use U*_R
    
    jmp     .flux_right          # S_R < 0 -> F_R
    
.hllc_star_L:
    # Compute U*_L and output F_L + S_L*(U*_L - U_L)
    # D_L = S_L - q*
    movsd   -496(%rbp), %xmm0    # S_L
    subsd   -440(%rbp), %xmm0    # S_L - q*
    movsd   %xmm0, -240(%rbp)    # D_L
    
    # Common factor: rho_L * N_L / D_L
    movsd   (%r11), %xmm0        # rho_L
    mulsd   -424(%rbp), %xmm0    # rho_L * N_L
    divsd   -240(%rbp), %xmm0    # / D_L
    movsd   %xmm0, -232(%rbp)    # factor_L
    
    # U*_L components:
    # mass: factor_L
    movsd   -232(%rbp), %xmm1
    movsd   %xmm1, -224(%rbp)
    
    # mx: factor_L * q*
    mulsd   -440(%rbp), %xmm1
    movsd   %xmm1, -216(%rbp)
    
    # my: factor_L * v_L
    movsd   -232(%rbp), %xmm1
    mulsd   16(%r11), %xmm1
    movsd   %xmm1, -208(%rbp)
    
    # mz: factor_L * w_L
    movsd   -232(%rbp), %xmm1
    mulsd   24(%r11), %xmm1
    movsd   %xmm1, -200(%rbp)
    
    # energy: (E_L*N_L + p**q* - p_L*u_L) / D_L
    movsd   -480(%rbp), %xmm1    # E_L
    mulsd   -424(%rbp), %xmm1    # E_L*N_L
    movsd   -432(%rbp), %xmm2    # p*
    mulsd   -440(%rbp), %xmm2    # p**q*
    addsd   %xmm2, %xmm1
    movsd   32(%r11), %xmm2      # p_L
    mulsd   8(%r11), %xmm2       # p_L*u_L
    subsd   %xmm2, %xmm1
    divsd   -240(%rbp), %xmm1    # / D_L
    movsd   %xmm1, -192(%rbp)
    
    # Now compute F_L + S_L*(U*_L - U_L) for each component
    xor     %ecx, %ecx
.hllc_L_loop:
    # Store offsets:
    # F_L at -400+8*ecx, U_L at -320+8*ecx, U*_L at -224+8*ecx
    movsd   -400(%rbp,%rcx,8), %xmm0   # F_L
    movsd   -224(%rbp,%rcx,8), %xmm1   # U*_L
    subsd   -320(%rbp,%rcx,8), %xmm1   # U*_L - U_L
    mulsd   -496(%rbp), %xmm1          # S_L * (U*_L - U_L)
    addsd   %xmm1, %xmm0               # F_L + ...
    
    mov     -504(%rbp), %rax
    mov     %r10, %rdx
    imul    $5, %rdx, %rdx
    add     %rcx, %rdx
    movsd   %xmm0, (%rax,%rdx,8)
    
    inc     %ecx
    cmp     $5, %ecx
    jl      .hllc_L_loop
    
    jmp     .face_done
    
.hllc_star_R:
    # Compute U*_R and output F_R + S_R*(U*_R - U_R)
    # D_R = S_R - q*
    movsd   -488(%rbp), %xmm0    # S_R
    subsd   -440(%rbp), %xmm0    # S_R - q*
    movsd   %xmm0, -184(%rbp)    # D_R
    
    # Common factor: rho_R * N_R / D_R
    movsd   (%rsi), %xmm0        # rho_R
    mulsd   -416(%rbp), %xmm0    # rho_R * N_R
    divsd   -184(%rbp), %xmm0    # / D_R
    movsd   %xmm0, -176(%rbp)    # factor_R
    
    # U*_R components:
    movsd   -176(%rbp), %xmm1
    movsd   %xmm1, -168(%rbp)    # mass
    
    mulsd   -440(%rbp), %xmm1
    movsd   %xmm1, -160(%rbp)    # mx
    
    movsd   -176(%rbp), %xmm1
    mulsd   16(%rsi), %xmm1
    movsd   %xmm1, -152(%rbp)    # my
    
    movsd   -176(%rbp), %xmm1
    mulsd   24(%rsi), %xmm1
    movsd   %xmm1, -144(%rbp)    # mz
    
    movsd   -472(%rbp), %xmm1    # E_R
    mulsd   -416(%rbp), %xmm1    # E_R*N_R
    movsd   -432(%rbp), %xmm2    # p*
    mulsd   -440(%rbp), %xmm2    # p**q*
    addsd   %xmm2, %xmm1
    movsd   32(%rsi), %xmm2      # p_R
    mulsd   8(%rsi), %xmm2       # p_R*u_R
    subsd   %xmm2, %xmm1
    divsd   -184(%rbp), %xmm1    # / D_R
    movsd   %xmm1, -136(%rbp)    # energy
    
    # Compute F_R + S_R*(U*_R - U_R)
    xor     %ecx, %ecx
.hllc_R_loop:
    movsd   -360(%rbp,%rcx,8), %xmm0   # F_R
    movsd   -168(%rbp,%rcx,8), %xmm1   # U*_R
    subsd   -280(%rbp,%rcx,8), %xmm1   # U*_R - U_R
    mulsd   -488(%rbp), %xmm1          # S_R * (U*_R - U_R)
    addsd   %xmm1, %xmm0               # F_R + ...
    
    mov     -504(%rbp), %rax
    mov     %r10, %rdx
    imul    $5, %rdx, %rdx
    add     %rcx, %rdx
    movsd   %xmm0, (%rax,%rdx,8)
    
    inc     %ecx
    cmp     $5, %ecx
    jl      .hllc_R_loop
    
    jmp     .face_done
    
.flux_left:
    # Output F_L
    mov     -504(%rbp), %rax
    mov     %r10, %rdx
    imul    $5, %rdx, %rdx
    
    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    movsd   %xmm0, (%rax,%rdx,8)
    
    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    mulsd   8(%r11), %xmm0
    addsd   32(%r11), %xmm0
    movsd   %xmm0, 8(%rax,%rdx,8)
    
    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    mulsd   16(%r11), %xmm0
    movsd   %xmm0, 16(%rax,%rdx,8)
    
    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    mulsd   24(%r11), %xmm0
    movsd   %xmm0, 24(%rax,%rdx,8)
    
    movsd   -480(%rbp), %xmm0
    addsd   32(%r11), %xmm0
    mulsd   8(%r11), %xmm0
    movsd   %xmm0, 32(%rax,%rdx,8)
    
    jmp     .face_done
    
.flux_right:
    # Output F_R
    mov     -504(%rbp), %rax
    mov     %r10, %rdx
    imul    $5, %rdx, %rdx
    
    movsd   (%rsi), %xmm0
    mulsd   8(%rsi), %xmm0
    movsd   %xmm0, (%rax,%rdx,8)
    
    movsd   (%rsi), %xmm0
    mulsd   8(%rsi), %xmm0
    mulsd   8(%rsi), %xmm0
    addsd   32(%rsi), %xmm0
    movsd   %xmm0, 8(%rax,%rdx,8)
    
    movsd   (%rsi), %xmm0
    mulsd   8(%rsi), %xmm0
    mulsd   16(%rsi), %xmm0
    movsd   %xmm0, 16(%rax,%rdx,8)
    
    movsd   (%rsi), %xmm0
    mulsd   8(%rsi), %xmm0
    mulsd   24(%rsi), %xmm0
    movsd   %xmm0, 24(%rax,%rdx,8)
    
    movsd   -472(%rbp), %xmm0
    addsd   32(%rsi), %xmm0
    mulsd   8(%rsi), %xmm0
    movsd   %xmm0, 32(%rax,%rdx,8)
    
    jmp     .face_done
    
.zero_flux:
    # Set flux to zero for this face
    mov     -504(%rbp), %rax
    mov     %r10, %rdx
    imul    $5, %rdx, %rdx
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rax,%rdx,8)
    movsd   %xmm0, 8(%rax,%rdx,8)
    movsd   %xmm0, 16(%rax,%rdx,8)
    movsd   %xmm0, 24(%rax,%rdx,8)
    movsd   %xmm0, 32(%rax,%rdx,8)
    
    jmp     .face_done
    
.face_done:
    inc     %r10
    jmp     .face_loop
    
.done:
    add     $512, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.half:
    .double 0.5
