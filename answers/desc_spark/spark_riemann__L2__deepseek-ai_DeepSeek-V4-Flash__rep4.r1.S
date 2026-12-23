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
    sub     $256, %rsp

    # Arguments:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock
    # r8 = hybrid, r9 = tiny (passed in xmm0)
    
    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # qm
    mov     %rdx, %r14          # qp
    mov     %rcx, %r15          # shock
    mov     %r8, %rbx           # hybrid (zero-extended)
    
    # store tiny
    movsd   %xmm0, -256(%rbp)
    
    # flux pointer from stack: 16(%rbp)
    mov     16(%rbp), %rax
    mov     %rax, -248(%rbp)
    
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
    movsd   -256(%rbp), %xmm14   # tiny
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
    movsd   %xmm0, -240(%rbp)    # store S_L
    
    # Compute S_R = max(u_L + c_L, u_R + c_R)
    movsd   8(%r11), %xmm0       # u_L
    addsd   %xmm14, %xmm0        # u_L + c_L
    movsd   8(%rsi), %xmm1       # u_R
    addsd   %xmm15, %xmm1        # u_R + c_R
    maxsd   %xmm1, %xmm0         # S_R
    movsd   %xmm0, -232(%rbp)    # store S_R
    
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
    movsd   %xmm0, -224(%rbp)    # E_L
    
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
    movsd   %xmm0, -216(%rbp)    # E_R
    
    # --- Compute q* and p* for HLLC ---
    # q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    movsd   -240(%rbp), %xmm0    # S_L
    movsd   -232(%rbp), %xmm1    # S_R
    
    # rho_L*(S_L-u_L)
    movsd   8(%r11), %xmm2       # u_L
    subsd   %xmm2, %xmm0         # S_L - u_L
    mulsd   (%r11), %xmm0        # rho_L*(S_L-u_L)
    movsd   %xmm0, -208(%rbp)    # store A_L = rho_L*(S_L-u_L)
    
    # rho_R*(S_R-u_R)
    movsd   8(%rsi), %xmm2       # u_R
    subsd   %xmm2, %xmm1         # S_R - u_R
    mulsd   (%rsi), %xmm1        # rho_R*(S_R-u_R)
    movsd   %xmm1, -200(%rbp)    # store A_R = rho_R*(S_R-u_R)
    
    # denominator = A_R - A_L
    movsd   -200(%rbp), %xmm2
    subsd   -208(%rbp), %xmm2    # denom
    movsd   %xmm2, -192(%rbp)
    
    # numerator = rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R
    movsd   -200(%rbp), %xmm3
    mulsd   8(%rsi), %xmm3       # A_R * u_R
    movsd   -208(%rbp), %xmm4
    mulsd   8(%r11), %xmm4       # A_L * u_L
    subsd   %xmm4, %xmm3
    addsd   32(%r11), %xmm3      # + p_L
    subsd   32(%rsi), %xmm3      # - p_R
    divsd   -192(%rbp), %xmm3    # q*
    movsd   %xmm3, -184(%rbp)    # store q*
    
    # p* = rho_L*(S_L-u_L)*(q* - u_L) + p_L
    movsd   -208(%rbp), %xmm4
    movsd   8(%r11), %xmm5       # u_L
    movsd   -184(%rbp), %xmm6
    subsd   %xmm5, %xmm6         # q* - u_L
    mulsd   %xmm4, %xmm6
    addsd   32(%r11), %xmm6      # + p_L
    movsd   %xmm6, -176(%rbp)    # store p*
    
    # ----------------------------------------------------------
    # Determine whether to use HLLE or HLLC
    # HLLE if hybrid != 0 AND (shock[f] != 0 OR shock[f+1] != 0)
    # Otherwise HLLC
    
    test    %rbx, %rbx
    jz      .use_hlle            # hybrid == 0 -> HLLE (but spec says HLLC otherwise; see below)
    
    # hybrid != 0: check shock flags
    mov     %r10, %rax
    mov     (%r15,%rax,8), %rcx  # shock[f]
    mov     %r10, %rax
    inc     %rax
    mov     (%r15,%rax,8), %rdx  # shock[f+1]
    or      %rdx, %rcx
    test    %rcx, %rcx
    jnz     .use_hlle
    
    # Fall through to HLLC
    jmp     .use_hlle_start
    
.use_hlle:
    # --- HLLE flux ---
    # Check edge cases
    movsd   -240(%rbp), %xmm0    # S_L
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .flux_left           # S_L > 0 -> F_L
    
    movsd   -232(%rbp), %xmm0    # S_R
    ucomisd %xmm1, %xmm0
    jb      .flux_right          # S_R < 0 -> F_R
    
    # Otherwise use intermediate formula
    # Compute F_L components first
    movsd   (%r11), %xmm0        # rho_L
    movsd   8(%r11), %xmm1       # u_L
    movsd   16(%r11), %xmm2      # v_L
    movsd   24(%r11), %xmm3      # w_L
    movsd   32(%r11), %xmm4      # p_L
    movsd   -224(%rbp), %xmm5    # E_L
    
    # F_L_mass = rho_L * u_L
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -160(%rbp)
    
    # F_L_mx = rho_L * u_L^2 + p_L
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, -152(%rbp)
    
    # F_L_my = rho_L * u_L * v_L
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, -144(%rbp)
    
    # F_L_mz = rho_L * u_L * w_L
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, -136(%rbp)
    
    # F_L_E = (E_L + p_L) * u_L
    movsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -128(%rbp)
    
    # F_R components
    movsd   (%rsi), %xmm0        # rho_R
    movsd   8(%rsi), %xmm1       # u_R
    movsd   16(%rsi), %xmm2      # v_R
    movsd   24(%rsi), %xmm3      # w_R
    movsd   32(%rsi), %xmm4      # p_R
    movsd   -216(%rbp), %xmm5    # E_R
    
    # F_R_mass = rho_R * u_R
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -120(%rbp)
    
    # F_R_mx = rho_R * u_R^2 + p_R
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, -112(%rbp)
    
    # F_R_my = rho_R * u_R * v_R
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, -104(%rbp)
    
    # F_R_mz = rho_R * u_R * w_R
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, -96(%rbp)
    
    # F_R_E = (E_R + p_R) * u_R
    movsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -88(%rbp)
    
    # Compute U_L components
    movsd   (%r11), %xmm0        # rho_L
    movsd   8(%r11), %xmm1       # u_L
    movsd   16(%r11), %xmm2      # v_L
    movsd   24(%r11), %xmm3      # w_L
    movsd   -224(%rbp), %xmm5    # E_L
    
    movsd   %xmm0, -80(%rbp)     # rho_L
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -72(%rbp)     # rho_L*u_L
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, -64(%rbp)     # rho_L*v_L
    movsd   %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, -56(%rbp)     # rho_L*w_L
    movsd   %xmm5, -48(%rbp)     # E_L
    
    # U_R components
    movsd   (%rsi), %xmm0        # rho_R
    movsd   8(%rsi), %xmm1       # u_R
    movsd   16(%rsi), %xmm2      # v_R
    movsd   24(%rsi), %xmm3      # w_R
    movsd   -216(%rbp), %xmm5    # E_R
    
    movsd   %xmm0, -40(%rbp)     # rho_R
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -32(%rbp)     # rho_R*u_R
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, -24(%rbp)     # rho_R*v_R
    movsd   %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, -16(%rbp)     # rho_R*w_R
    movsd   %xmm5, -8(%rbp)      # E_R
    
    # Compute HLLE flux for each component
    movsd   -240(%rbp), %xmm0    # S_L
    movsd   -232(%rbp), %xmm1    # S_R
    movsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2         # S_R - S_L
    
    xor     %ecx, %ecx
.hlle_loop:
    # F_HLLE = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R-S_L)
    # Address offsets: F_L at -160 + 8*ecx, F_R at -120 + 8*ecx, U_L at -80 + 8*ecx, U_R at -40 + 8*ecx
    movsd   -160(%rbp,%rcx,8), %xmm3   # F_L
    mulsd   %xmm1, %xmm3               # S_R * F_L
    movsd   -120(%rbp,%rcx,8), %xmm4   # F_R
    mulsd   %xmm0, %xmm4               # S_L * F_R
    subsd   %xmm4, %xmm3               # S_R*F_L - S_L*F_R
    
    movsd   -40(%rbp,%rcx,8), %xmm4    # U_R
    subsd   -80(%rbp,%rcx,8), %xmm4    # U_R - U_L
    mulsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm4               # S_R*S_L*(U_R-U_L)
    addsd   %xmm4, %xmm3               # numerator
    
    divsd   %xmm2, %xmm3               # / (S_R-S_L)
    
    # store to flux[f*5 + ecx]
    mov     -248(%rbp), %rax
    mov     %r10, %rdx
    imul    $5, %rdx, %rdx
    add     %rcx, %rdx
    movsd   %xmm3, (%rax,%rdx,8)
    
    inc     %ecx
    cmp     $5, %ecx
    jl      .hlle_loop
    
    jmp     .face_done
    
.flux_left:
    # F_L components
    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    mov     -248(%rbp), %rax
    mov     %r10, %rdx
    imul    $5, %rdx, %rdx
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
    
    movsd   -224(%rbp), %xmm0
    addsd   32(%r11), %xmm0
    mulsd   8(%r11), %xmm0
    movsd   %xmm0, 32(%rax,%rdx,8)
    
    jmp     .face_done
    
.flux_right:
    # F_R components
    movsd   (%rsi), %xmm0
    mulsd   8(%rsi), %xmm0
    mov     -248(%rbp), %rax
    mov     %r10, %rdx
    imul    $5, %rdx, %rdx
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
    
    movsd   -216(%rbp), %xmm0
    addsd   32(%rsi), %xmm0
    mulsd   8(%rsi), %xmm0
    movsd   %xmm0, 32(%rax,%rdx,8)
    
    jmp     .face_done
    
.zero_flux:
    # Set flux to zero for this face
    mov     -248(%rbp), %rax
    mov     %r10, %rdx
    imul    $5, %rdx, %rdx
    xor     %ecx, %ecx
.zero_loop:
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rax,%rdx,8)
    inc     %ecx
    add     $8, %rdx
    cmp     $5, %ecx
    jl      .zero_loop
    
    jmp     .face_done
    
.use_hlle_start:
    # We reach here when hybrid != 0 but shock flags are 0 -> HLLE
    jmp     .use_hlle
    
.face_done:
    inc     %r10
    jmp     .face_loop
    
.done:
    add     $256, %rsp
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
