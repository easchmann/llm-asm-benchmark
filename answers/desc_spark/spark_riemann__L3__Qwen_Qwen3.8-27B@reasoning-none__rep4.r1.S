    .text
    .globl spark_riemann
    .type spark_riemann, @function

# spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
#
# System V x86-64 calling convention:
#   rdi = n
#   rsi = qm
#   rdx = qp
#   rcx = shock
#   r8  = hybrid
#   xmm0 = tiny
#   r9  = flux

spark_riemann:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rsi
    push rdx
    push rcx
    push r8
    push r9
    mov rbp, rsp
    sub rsp, 320

    # Save arguments to stack
    mov [rbp-8], rdi       # n
    mov [rbp-16], rsi     # qm
    mov [rbp-24], rdx     # qp
    mov [rbp-32], rcx     # shock
    mov [rbp-40], r8      # hybrid
    movsd [rbp-48], xmm0 # tiny
    mov [rbp-56], r9      # flux

    # Initialize loop counter
    xor r11, r11           # f = 0

.loop:
    cmp r11, [rbp-8]
    jg .done

    # f = r11
    # L base = qp + 7*f (cell f-1's right face, array index (f-1)+1 = f)
    mov r12, [rbp-24]     # qp
    lea r13, [r12 + r11*56]  # r13 = qp + f*56 = L base

    # R base = qm + 7*(f+1) (cell f's left face, array index f+1)
    mov r14, [rbp-16]     # qm
    lea r15, [r14 + (r11+1)*56]  # r15 = qm + (f+1)*56 = R base

    # Load left state
    movsd xmm0, [r13]          # rho_L
    movsd xmm1, [r13+8]        # u_L
    movsd xmm2, [r13+16]       # v_L
    movsd xmm3, [r13+24]       # w_L
    movsd xmm4, [r13+32]       # p_L
    movsd xmm5, [r13+40]       # gamma_L
    movsd xmm6, [r13+48]       # ie_L

    # Load right state
    movsd xmm7, [r15]          # rho_R
    movsd xmm8, [r15+8]        # u_R
    movsd xmm9, [r15+16]       # v_R
    movsd xmm10, [r15+24]      # w_R
    movsd xmm11, [r15+32]      # p_R
    movsd xmm12, [r15+40]      # gamma_R
    movsd xmm13, [r15+48]      # ie_R

    # Check if any density or pressure is in (0, tiny)
    movsd xmm14, [rbp-48]      # tiny

    # Check rho_L: 0 < rho_L < tiny
    movsd xmm15, [r13]         # rho_L
    xorpd xmm0, xmm0
    ucomisd xmm0, xmm15
    jbe .check_r    # if rho_L <= 0, skip (shouldn't happen per problem statement)
    ucomisd xmm15, xmm14
    jae .check_r    # if rho_L >= tiny, OK

    # rho_L is in (0, tiny) -> flux = 0
    jmp .zero_flux

    .check_r:
    # Check rho_R
    movsd xmm15, [r15]         # rho_R
    ucomisd xmm0, xmm15
    jbe .check_pl
    ucomisd xmm15, xmm14
    jae .check_pl

    jmp .zero_flux

    .check_pl:
    # Check p_L
    movsd xmm15, [r13+32]      # p_L
    ucomisd xmm0, xmm15
    jbe .check_pr
    ucomisd xmm15, xmm14
    jae .check_pr

    jmp .zero_flux

    .check_pr:
    # Check p_R
    movsd xmm15, [r15+32]      # p_R
    ucomisd xmm0, xmm15
    jbe .compute
    ucomisd xmm15, xmm14
    jae .compute

    jmp .zero_flux

    .zero_flux:
    # Set all 5 flux components to 0
    xorpd xmm0, xmm0
    mov r12, [rbp-56]      # flux
    lea r13, [r12 + r11*40]  # flux + f*40
    movsd [r13], xmm0
    movsd [r13+8], xmm0
    movsd [r13+16], xmm0
    movsd [r13+24], xmm0
    movsd [r13+32], xmm0
    jmp .next

    .compute:
    # Reload left state values (they were overwritten)
    movsd xmm0, [r13]        # rho_L
    movsd xmm1, [r13+8]      # u_L
    movsd xmm2, [r13+16]     # v_L
    movsd xmm3, [r13+24]     # w_L
    movsd xmm4, [r13+32]     # p_L
    movsd xmm5, [r13+40]     # gamma_L
    movsd xmm6, [r13+48]     # ie_L

    movsd xmm7, [r15]        # rho_R
    movsd xmm8, [r15+8]      # u_R
    movsd xmm9, [r15+16]     # v_R
    movsd xmm10, [r15+24]    # w_R
    movsd xmm11, [r15+32]    # p_R
    movsd xmm12, [r15+40]    # gamma_R
    movsd xmm13, [r15+48]    # ie_R

    # Compute sound speeds
    # cs_L = sqrt(gamma_L * p_L / rho_L)
    movsd xmm14, xmm5        # gamma_L
    mulsd xmm14, xmm4        # gamma_L * p_L
    divsd xmm14, xmm0        # / rho_L
    sqrtsd xmm14, xmm14      # cs_L

    # cs_R = sqrt(gamma_R * p_R / rho_R)
    movsd xmm15, xmm12       # gamma_R
    mulsd xmm15, xmm11       # gamma_R * p_R
    divsd xmm15, xmm7        # / rho_R
    sqrtsd xmm15, xmm15      # cs_R

    # SL = min(u_L - cs_L, u_R - cs_R)
    movsd xmm14, xmm1        # u_L
    subsd xmm14, [r15+8*0]   # wait, cs_L is in xmm14, need to save it
    # Let me recompute more carefully
    # Save cs_L and cs_R
    # cs_L = sqrt(gamma_L * p_L / rho_L)
    movsd xmm14, xmm5        # gamma_L
    mulsd xmm14, xmm4        # gamma_L * p_L
    divsd xmm14, xmm0        # / rho_L
    sqrtsd xmm14, xmm14      # cs_L
    movsd [rbp-64], xmm14    # save cs_L

    # cs_R = sqrt(gamma_R * p_R / rho_R)
    movsd xmm14, xmm12       # gamma_R
    mulsd xmm14, xmm11       # gamma_R * p_R
    divsd xmm14, xmm7        # / rho_R
    sqrtsd xmm14, xmm14      # cs_R
    movsd [rbp-72], xmm14    # save cs_R

    # SL = min(u_L - cs_L, u_R - cs_R)
    movsd xmm14, [rbp-64]    # cs_L
    movsd xmm15, xmm1        # u_L
    subsd xmm15, xmm14       # u_L - cs_L
    movsd xmm14, [rbp-72]    # cs_R
    movsd xmm14, xmm8        # wait, u_R
    # Let me do this step by step
    # u_L - cs_L
    movsd xmm14, [rbp-64]    # cs_L
    movsd xmm15, xmm1        # u_L
    subsd xmm15, xmm14       # u_L - cs_L
    # u_R - cs_R
    movsd xmm14, [rbp-72]    # cs_R
    subsd xmm14, xmm8        # u_R - cs_R  (xmm8 is u_R)
    # Wait, xmm14 was cs_R, I need u_R - cs_R
    # Let me reload
    movsd xmm14, [rbp-72]    # cs_R
    movsd xmm14, xmm8        # oops, I'm overwriting
    # Let me be more careful
    movsd xmm14, [rbp-64]    # cs_L
    movsd xmm15, xmm1        # u_L
    subsd xmm15, xmm14       # xmm15 = u_L - cs_L
    movsd xmm14, [rbp-72]    # cs_R
    subsd xmm14, xmm8        # xmm14 = u_R - cs_R  (xmm8 still u_R)
    # SL = min(xmm15, xmm14)
    minsd xmm15, xmm14
    movsd [rbp-80], xmm15    # save SL

    # SR = max(u_L + cs_L, u_R + cs_R)
    movsd xmm14, [rbp-64]    # cs_L
    addsd xmm14, xmm1        # u_L + cs_L  (xmm1 is u_L)
    movsd xmm15, [rbp-72]    # cs_R
    addsd xmm15, xmm8        # u_R + cs_R  (xmm8 is u_R)
    maxsd xmm14, xmm15
    movsd [rbp-88], xmm14    # save SR

    # Compute total energies
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + ie_L
    movsd xmm14, xmm1        # u_L
    mulsd xmm14, xmm14       # u_L^2
    movsd xmm15, xmm2        # v_L
    mulsd xmm15, xmm15       # v_L^2
    addsd xmm14, xmm15       # u_L^2 + v_L^2
    movsd xmm15, xmm3        # w_L
    mulsd xmm15, xmm15       # w_L^2
    addsd xmm14, xmm15       # u_L^2 + v_L^2 + w_L^2
    mulsd xmm14, xmm0        # rho_L * (...)
    # Now multiply by 0.5
    # 0.5 as double: 0x3FE0000000000000
    movabs rax, 0x3FE0000000000000
    movq xmm15, rax
    mulsd xmm14, xmm15       # 0.5 * rho_L * (...)
    addsd xmm14, xmm6        # + ie_L
    movsd [rbp-96], xmm14    # save E_L

    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + ie_R
    movsd xmm14, xmm8        # u_R
    mulsd xmm14, xmm14       # u_R^2
    movsd xmm15, xmm9        # v_R
    mulsd xmm15, xmm15       # v_R^2
    addsd xmm14, xmm15       # u_R^2 + v_R^2
    movsd xmm15, xmm10       # w_R
    mulsd xmm15, xmm15       # w_R^2
    addsd xmm14, xmm15       # u_R^2 + v_R^2 + w_R^2
    mulsd xmm14, xmm7        # rho_R * (...)
    movabs rax, 0x3FE0000000000000
    movq xmm15, rax
    mulsd xmm14, xmm15       # 0.5 * rho_R * (...)
    addsd xmm14, xmm13       # + ie_R
    movsd [rbp-104], xmm14   # save E_R

    # Reload key values
    movsd xmm0, [r13]        # rho_L
    movsd xmm1, [r13+8]      # u_L
    movsd xmm2, [r13+16]     # v_L
    movsd xmm3, [r13+24]     # w_L
    movsd xmm4, [r13+32]     # p_L
    movsd [rbp-112], xmm1    # save u_L
    movsd [rbp-120], xmm2    # save v_L
    movsd [rbp-128], xmm3    # save w_L

    movsd xmm5, [r15]        # rho_R
    movsd xmm6, [r15+8]      # u_R
    movsd xmm7, [r15+16]     # v_R
    movsd xmm8, [r15+24]     # w_R
    movsd xmm9, [r15+32]     # p_R
    movsd [rbp-136], xmm6    # save u_R
    movsd [rbp-144], xmm7    # save v_R
    movsd [rbp-152], xmm8    # save w_R

    # Compute conserved vectors
    # Left: (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd xmm10, xmm1        # u_L
    mulsd xmm10, xmm0        # rho_L * u_L
    movsd [rbp-160], xmm10   # save rho_L*u_L

    movsd xmm10, xmm2        # v_L
    mulsd xmm10, xmm0        # rho_L * v_L
    movsd [rbp-168], xmm10   # save rho_L*v_L

    movsd xmm10, xmm3        # w_L
    mulsd xmm10, xmm0        # rho_L * w_L
    movsd [rbp-176], xmm10   # save rho_L*w_L

    movsd [rbp-184], xmm0    # save rho_L
    movsd [rbp-192], [rbp-96]  # save E_L (already saved)

    # Right: (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    movsd xmm10, xmm6        # u_R
    mulsd xmm10, xmm5        # rho_R * u_R
    movsd [rbp-200], xmm10   # save rho_R*u_R

    movsd xmm10, xmm7        # v_R
    mulsd xmm10, xmm5        # rho_R * v_R
    movsd [rbp-208], xmm10   # save rho_R*v_R

    movsd xmm10, xmm8        # w_R
    mulsd xmm10, xmm5        # rho_R * w_R
    movsd [rbp-216], xmm10   # save rho_R*w_R

    movsd [rbp-224], xmm5    # save rho_R
    movsd [rbp-232], [rbp-104]  # save E_R (already saved)

    # Compute physical fluxes
    # Left physical flux: (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L + p_L)*u_L)
    movsd xmm10, [rbp-160]   # rho_L*u_L
    movsd [rbp-240], xmm10   # flux_L[0] = rho_L*u_L

    # rho_L*u_L^2 + p_L
    movsd xmm10, [rbp-160]   # rho_L*u_L
    movsd xmm14, [rbp-112]   # u_L
    mulsd xmm10, xmm14       # rho_L*u_L^2
    addsd xmm10, xmm4        # + p_L
    movsd [rbp-248], xmm10   # flux_L[1]

    # rho_L*u_L*v_L
    movsd xmm10, [rbp-160]   # rho_L*u_L
    movsd xmm14, [rbp-120]   # v_L
    mulsd xmm10, xmm14       # rho_L*u_L*v_L
    movsd [rbp-256], xmm10   # flux_L[2]

    # rho_L*u_L*w_L
    movsd xmm10, [rbp-160]   # rho_L*u_L
    movsd xmm14, [rbp-128]   # w_L
    mulsd xmm10, xmm14       # rho_L*u_L*w_L
    movsd [rbp-264], xmm10   # flux_L[3]

    # (E_L + p_L)*u_L
    movsd xmm10, [rbp-96]    # E_L
    addsd xmm10, xmm4        # E_L + p_L
    movsd xmm14, [rbp-112]   # u_L
    mulsd xmm10, xmm14       # (E_L + p_L)*u_L
    movsd [rbp-272], xmm10   # flux_L[4]

    # Right physical flux: (rho_R*u_R, rho_R*u_R^2 + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R + p_R)*u_R)
    movsd xmm10, [rbp-200]   # rho_R*u_R
    movsd [rbp-280], xmm10   # flux_R[0]

    # rho_R*u_R^2 + p_R
    movsd xmm10, [rbp-200]   # rho_R*u_R
    movsd xmm14, [rbp-136]   # u_R
    mulsd xmm10, xmm14       # rho_R*u_R^2
    addsd xmm10, xmm9        # + p_R
    movsd [rbp-288], xmm10   # flux_R[1]

    # rho_R*u_R*v_R
    movsd xmm10, [rbp-200]   # rho_R*u_R
    movsd xmm14, [rbp-144]   # v_R
    mulsd xmm10, xmm14       # rho_R*u_R*v_R
    movsd [rbp-296], xmm10   # flux_R[2]

    # rho_R*u_R*w_R
    movsd xmm10, [rbp-200]   # rho_R*u_R
    movsd xmm14, [rbp-152]   # w_R
    mulsd xmm10, xmm14       # rho_R*u_R*w_R
    movsd [rbp-304], xmm10   # flux_R[3]

    # (E_R + p_R)*u_R
    movsd xmm10, [rbp-104]   # E_R
    addsd xmm10, xmm9        # E_R + p_R
    movsd xmm14, [rbp-136]   # u_R
    mulsd xmm10, xmm14       # (E_R + p_R)*u_R
    movsd [rbp-312], xmm10   # flux_R[4]

    # Now determine which solver to use
    # Check hybrid and shock flags
    mov r12, [rbp-40]        # hybrid
    test r12, r12
    jz .hllc

    # Check shock flags for cell f-1 (index f) and cell f (index f+1)
    mov r12, [rbp-32]        # shock
    mov r13, [rbp-8]         # n (not needed here)
    # shock[f] is for cell f-1
    mov r13, [rbp-32]        # shock
    mov r13, [r13 + r11*8]   # shock[f]
    test r13, r13
    jnz .hllc_hlle

    # shock[f+1] is for cell f
    lea r13, [r12 + (r11+1)*8]
    mov r13, [r13]
    test r13, r13
    jnz .hllc_hlle

    .hllc:
    # HLLC solver
    # Check if SL >= 0
    movsd xmm14, [rbp-80]    # SL
    xorpd xmm15, xmm15
    ucomisd xmm15, xmm14
    ja .hllc_sl_nonneg        # if SL > 0, flux = left physical flux
    # Check if SL == 0
    ucomisd xmm14, xmm15
    je .hllc_sl_nonneg

    # SL < 0, continue with HLLC
    .hllc_sl_neg:
    # Check if SR < 0
    movsd xmm14, [rbp-88]    # SR
    ucomisd xmm15, xmm14
    ja .hllc_sr_nonneg        # if SR > 0, continue
    # Check if SR == 0
    ucomisd xmm14, xmm15
    je .hllc_sr_nonneg

    # SR < 0, flux = right physical flux
    jmp .copy_right_flux

    .hllc_sr_nonneg:
    # SR >= 0, continue with HLLC (SL < 0 <= SR)
    # Compute contact speed qs
    # qs = (rhoR uR (SR - uR) - rhoL uL (SL - uL) + pL - pR) / (rhoR (SR - uR) - rhoL (SL - uL))

    # Numerator: rhoR uR (SR - uR) - rhoL uL (SL - uL) + pL - pR
    # rhoR uR (SR - uR)
    movsd xmm14, [rbp-88]    # SR
    movsd xmm15, [rbp-136]   # u_R
    subsd xmm14, xmm15       # SR - u_R
    movsd xmm15, [rbp-200]   # rho_R * u_R
    mulsd xmm14, xmm15       # rho_R*u_R*(SR - u_R)

    # rhoL uL (SL - uL)
    movsd xmm15, [rbp-80]    # SL
    movsd xmm10, [rbp-112]   # u_L
    subsd xmm15, xmm10       # SL - u_L
    movsd xmm10, [rbp-160]   # rho_L * u_L
    mulsd xmm15, xmm10       # rho_L*u_L*(SL - u_L)

    # pL - pR
    movsd xmm10, xmm4        # p_L
    subsd xmm10, xmm9        # p_L - p_R

    # Combine: rhoR uR (SR - uR) - rhoL uL (SL - uL) + (pL - pR)
    subsd xmm14, xmm15       # rhoR uR (SR - uR) - rhoL uL (SL - u_L)
    addsd xmm14, xmm10       # + (pL - pR)
    movsd [rbp-160+32], xmm14  # save numerator (at rbp-128+8 = rbp-120, let me use rbp-176)
    movsd [rbp-176+16], xmm14  # Actually let me use a different location
    movsd [rbp-232+16], xmm14  # save numerator

    # Denominator: rhoR (SR - uR) - rhoL (SL - uL)
    # rhoR (SR - uR)
    movsd xmm15, [rbp-88]    # SR
    movsd xmm14, [rbp-136]   # u_R
    subsd xmm15, xmm14       # SR - u_R
    movsd xmm14, [rbp-224]   # rho_R
    mulsd xmm15, xmm14       # rho_R*(SR - u_R)

    # rhoL (SL - uL)
    movsd xmm14, [rbp-80]    # SL
    movsd xmm10, [rbp-112]   # u_L
    subsd xmm14, xmm10       # SL - u_L
    movsd xmm10, [rbp-184]   # rho_L
    mulsd xmm14, xmm10       # rho_L*(SL - u_L)

    # Denominator = rhoR (SR - uR) - rhoL (SL - uL)
    subsd xmm15, xmm14
    movsd [rbp-240+8], xmm15  # save denominator

    # qs = numerator / denominator
    movsd xmm14, [rbp-232+16]  # numerator
    movsd xmm15, [rbp-240+8]   # denominator
    divsd xmm14, xmm15         # qs
    movsd [rbp-248+8], xmm14  # save qs

    # Compute contact pressure ps = rhoL (SL - uL)(qs - uL) + pL
    # rhoL (SL - uL)
    movsd xmm15, [rbp-80]    # SL
    movsd xmm14, [rbp-112]   # u_L
    subsd xmm15, xmm14       # SL - u_L
    movsd xmm14, [rbp-184]   # rho_L
    mulsd xmm15, xmm14       # rho_L*(SL - u_L)

    # qs - uL
    movsd xmm14, [rbp-248+8]  # qs
    movsd xmm10, [rbp-112]   # u_L
    subsd xmm14, xmm10       # qs - u_L

    # rhoL (SL - uL)(qs - uL)
    mulsd xmm15, xmm14

    # + pL
    addsd xmm15, xmm4        # ps

    movsd [rbp-256+8], xmm15  # save ps

    # Determine which side to use
    # If qs >= 0, use left side with S = SL
    movsd xmm14, [rbp-248+8]  # qs
    xorpd xmm15, xmm15
    ucomisd xmm15, xmm14
    ja .hllc_use_left        # if qs > 0, use left
    ucomisd xmm14, xmm15
    je .hllc_use_left        # if qs == 0, use left

    # qs < 0, check if SR >= 0
    movsd xmm14, [rbp-88]    # SR
    ucomisd xmm15, xmm14
    ja .hllc_use_right       # if SR > 0, use right
    ucomisd xmm14, xmm15
    je .hllc_use_right       # if SR == 0, use right

    # SR < 0, flux = right physical flux
    jmp .copy_right_flux

    .hllc_use_left:
    # Use left side, S = SL
    movsd xmm14, [rbp-80]    # S = SL
    movsd [rbp-264+8], xmm14  # save S

    # r = (S - u) / (S - qs)
    # S - u (u = u_L)
    movsd xmm15, [rbp-264+8]  # S
    movsd xmm14, [rbp-112]   # u_L
    subsd xmm15, xmm14       # S - u_L

    # S - qs
    movsd xmm14, [rbp-264+8]  # S
    movsd xmm10, [rbp-248+8]  # qs
    subsd xmm14, xmm10       # S - qs

    # r = (S - u) / (S - qs)
    divsd xmm15, xmm14
    movsd [rbp-272+8], xmm15  # save r

    # Compute star state for left side
    # density*r
    movsd xmm14, [rbp-184]   # rho_L
    mulsd xmm14, [rbp-272+8]  # * r
    movsd [rbp-280+8], xmm14  # star_rho

    # density*r*qs
    movsd xmm14, [rbp-280+8]  # star_rho
    movsd xmm15, [rbp-248+8]  # qs
    mulsd xmm14, xmm15
    movsd [rbp-288+8], xmm14  # star_xmom

    # density*v*r
    movsd xmm14, [rbp-120]   # v_L
    movsd xmm15, [rbp-184]   # rho_L
    mulsd xmm14, xmm15       # rho_L * v_L
    mulsd xmm14, [rbp-272+8]  # * r
    movsd [rbp-296+8], xmm14  # star_ymom

    # density*w*r
    movsd xmm14, [rbp-128]   # w_L
    movsd xmm15, [rbp-184]   # rho_L
    mulsd xmm14, xmm15       # rho_L * w_L
    mulsd xmm14, [rbp-272+8]  # * r
    movsd [rbp-304+8], xmm14  # star_zmom

    # E*r + (ps*qs - pressure*u)/(S - qs)
    # E*r
    movsd xmm14, [rbp-96]    # E_L
    mulsd xmm14, [rbp-272+8]  # * r

    # ps*qs
    movsd xmm15, [rbp-256+8]  # ps
    movsd xmm10, [rbp-248+8]  # qs
    mulsd xmm15, xmm10       # ps*qs

    # pressure*u (p_L * u_L)
    movsd xmm10, xmm4        # p_L
    movsd xmm14, [rbp-112]   # u_L
    mulsd xmm10, xmm14       # p_L * u_L

    # ps*qs - pressure*u
    subsd xmm15, xmm10

    # (S - qs)
    movsd xmm14, [rbp-264+8]  # S
    movsd xmm10, [rbp-248+8]  # qs
    subsd xmm14, xmm10       # S - qs

    # (ps*qs - pressure*u)/(S - qs)
    divsd xmm15, xmm14

    # E*r + (ps*qs - pressure*u)/(S - qs)
    addsd xmm14, xmm15       # Wait, xmm14 was (S-qs), need to reload
    # Let me redo
    movsd xmm14, [rbp-96]    # E_L
    mulsd xmm14, [rbp-272+8]  # * r
    movsd [rbp-312+8], xmm14  # temp save

    # ps*qs - pressure*u
    movsd xmm14, [rbp-256+8]  # ps
    movsd xmm15, [rbp-248+8]  # qs
    mulsd xmm14, xmm15       # ps*qs
    movsd xmm15, xmm4        # p_L
    movsd xmm10, [rbp-112]   # u_L
    mulsd xmm15, xmm10       # p_L * u_L
    subsd xmm14, xmm15       # ps*qs - p_L*u_L

    # (S - qs)
    movsd xmm15, [rbp-264+8]  # S
    movsd xmm10, [rbp-248+8]  # qs
    subsd xmm15, xmm10       # S - qs

    # (ps*qs - pressure*u)/(S - qs)
    divsd xmm14, xmm15

    # E*r + that
    addsd xmm14, [rbp-312+8]  # E*r
    movsd [rbp-312+8], xmm14  # star_energy

    # Flux = left physical flux + S * (star - left conserved)
    # Left physical flux is at rbp-240, rbp-248, rbp-256, rbp-264, rbp-272
    # Left conserved: rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L
    # Star state: [rbp-280+8], [rbp-288+8], [rbp-296+8], [rbp-304+8], [rbp-312+8]

    # Component 0: flux_L[0] + S * (star_rho - rho_L)
    movsd xmm14, [rbp-240]    # flux_L[0]
    movsd xmm15, [rbp-280+8]  # star_rho
    movsd xmm10, [rbp-184]    # rho_L
    subsd xmm15, xmm10        # star_rho - rho_L
    movsd xmm10, [rbp-264+8]  # S
    mulsd xmm15, xmm10        # S * (star_rho - rho_L)
    addsd xmm14, xmm15
    movsd [rbp-320], xmm14    # result[0]

    # Component 1: flux_L[1] + S * (star_xmom - rho_L*u_L)
    movsd xmm14, [rbp-248]    # flux_L[1]
    movsd xmm15, [rbp-288+8]  # star_xmom
    movsd xmm10, [rbp-160]    # rho_L*u_L
    subsd xmm15, xmm10
    movsd xmm10, [rbp-264+8]  # S
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    movsd [rbp-328], xmm14    # result[1]

    # Component 2: flux_L[2] + S * (star_ymom - rho_L*v_L)
    movsd xmm14, [rbp-256]    # flux_L[2]
    movsd xmm15, [rbp-296+8]  # star_ymom
    movsd xmm10, [rbp-168]    # rho_L*v_L
    subsd xmm15, xmm10
    movsd xmm10, [rbp-264+8]  # S
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    movsd [rbp-336], xmm14    # result[2]

    # Component 3: flux_L[3] + S * (star_zmom - rho_L*w_L)
    movsd xmm14, [rbp-264]    # flux_L[3]
    movsd xmm15, [rbp-304+8]  # star_zmom
    movsd xmm10, [rbp-176]    # rho_L*w_L
    subsd xmm15, xmm10
    movsd xmm10, [rbp-264+8]  # S
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    movsd [rbp-344], xmm14    # result[3]

    # Component 4: flux_L[4] + S * (star_energy - E_L)
    movsd xmm14, [rbp-272]    # flux_L[4]
    movsd xmm15, [rbp-312+8]  # star_energy
    movsd xmm10, [rbp-96]     # E_L
    subsd xmm15, xmm10
    movsd xmm10, [rbp-264+8]  # S
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    movsd [rbp-352], xmm14    # result[4]

    jmp .store_flux

    .hllc_use_right:
    # Use right side, S = SR
    movsd xmm14, [rbp-88]    # S = SR
    movsd [rbp-264+8], xmm14  # save S

    # r = (S - u) / (S - qs)
    # S - u (u = u_R)
    movsd xmm15, [rbp-264+8]  # S
    movsd xmm14, [rbp-136]   # u_R
    subsd xmm15, xmm14       # S - u_R

    # S - qs
    movsd xmm14, [rbp-264+8]  # S
    movsd xmm10, [rbp-248+8]  # qs
    subsd xmm14, xmm10       # S - qs

    # r = (S - u) / (S - qs)
    divsd xmm15, xmm14
    movsd [rbp-272+8], xmm15  # save r

    # Compute star state for right side
    # density*r
    movsd xmm14, [rbp-224]   # rho_R
    mulsd xmm14, [rbp-272+8]  # * r
    movsd [rbp-280+8], xmm14  # star_rho

    # density*r*qs
    movsd xmm14, [rbp-280+8]  # star_rho
    movsd xmm15, [rbp-248+8]  # qs
    mulsd xmm14, xmm15
    movsd [rbp-288+8], xmm14  # star_xmom

    # density*v*r
    movsd xmm14, [rbp-144]   # v_R
    movsd xmm15, [rbp-224]   # rho_R
    mulsd xmm14, xmm15       # rho_R * v_R
    mulsd xmm14, [rbp-272+8]  # * r
    movsd [rbp-296+8], xmm14  # star_ymom

    # density*w*r
    movsd xmm14, [rbp-152]   # w_R
    movsd xmm15, [rbp-224]   # rho_R
    mulsd xmm14, xmm15       # rho_R * w_R
    mulsd xmm14, [rbp-272+8]  # * r
    movsd [rbp-304+8], xmm14  # star_zmom

    # E*r + (ps*qs - pressure*u)/(S - qs)
    # E*r
    movsd xmm14, [rbp-104]   # E_R
    mulsd xmm14, [rbp-272+8]  # * r
    movsd [rbp-312+8], xmm14  # temp save

    # ps*qs
    movsd xmm15, [rbp-256+8]  # ps
    movsd xmm10, [rbp-248+8]  # qs
    mulsd xmm15, xmm10       # ps*qs

    # pressure*u (p_R * u_R)
    movsd xmm10, xmm9        # p_R
    movsd xmm14, [rbp-136]   # u_R
    mulsd xmm10, xmm14       # p_R * u_R

    # ps*qs - pressure*u
    subsd xmm15, xmm10

    # (S - qs)
    movsd xmm14, [rbp-264+8]  # S
    movsd xmm10, [rbp-248+8]  # qs
    subsd xmm14, xmm10       # S - qs

    # (ps*qs - pressure*u)/(S - qs)
    divsd xmm15, xmm14

    # E*r + (ps*qs - pressure*u)/(S - qs)
    addsd xmm15, [rbp-312+8]  # E*r
    movsd [rbp-312+8], xmm15  # star_energy

    # Flux = right physical flux + S * (star - right conserved)
    # Right physical flux is at rbp-280, rbp-288, rbp-296, rbp-304, rbp-312
    # Right conserved: rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R
    # Star state: [rbp-280+8], [rbp-288+8], [rbp-296+8], [rbp-304+8], [rbp-312+8]

    # Component 0: flux_R[0] + S * (star_rho - rho_R)
    movsd xmm14, [rbp-280]    # flux_R[0]
    movsd xmm15, [rbp-280+8]  # star_rho
    movsd xmm10, [rbp-224]    # rho_R
    subsd xmm15, xmm10
    movsd xmm10, [rbp-264+8]  # S
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    movsd [rbp-320], xmm14    # result[0]

    # Component 1: flux_R[1] + S * (star_xmom - rho_R*u_R)
    movsd xmm14, [rbp-288]    # flux_R[1]
    movsd xmm15, [rbp-288+8]  # star_xmom
    movsd xmm10, [rbp-200]    # rho_R*u_R
    subsd xmm15, xmm10
    movsd xmm10, [rbp-264+8]  # S
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    movsd [rbp-328], xmm14    # result[1]

    # Component 2: flux_R[2] + S * (star_ymom - rho_R*v_R)
    movsd xmm14, [rbp-296]    # flux_R[2]
    movsd xmm15, [rbp-296+8]  # star_ymom
    movsd xmm10, [rbp-208]    # rho_R*v_R
    subsd xmm15, xmm10
    movsd xmm10, [rbp-264+8]  # S
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    movsd [rbp-336], xmm14    # result[2]

    # Component 3: flux_R[3] + S * (star_zmom - rho_R*w_R)
    movsd xmm14, [rbp-304]    # flux_R[3]
    movsd xmm15, [rbp-304+8]  # star_zmom
    movsd xmm10, [rbp-216]    # rho_R*w_R
    subsd xmm15, xmm10
    movsd xmm10, [rbp-264+8]  # S
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    movsd [rbp-344], xmm14    # result[3]

    # Component 4: flux_R[4] + S * (star_energy - E_R)
    movsd xmm14, [rbp-312]    # flux_R[4]
    movsd xmm15, [rbp-312+8]  # star_energy
    movsd xmm10, [rbp-104]    # E_R
    subsd xmm15, xmm10
    movsd xmm10, [rbp-264+8]  # S
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    movsd [rbp-352], xmm14    # result[4]

    jmp .store_flux

    .hllc_sl_nonneg:
    # SL >= 0, flux = left physical flux
    jmp .copy_left_flux

    .copy_left_flux:
    # Copy left physical flux to result
    movsd [rbp-320], [rbp-240]
    movsd [rbp-328], [rbp-248]
    movsd [rbp-336], [rbp-256]
    movsd [rbp-344], [rbp-264]
    movsd [rbp-352], [rbp-272]
    jmp .store_flux

    .copy_right_flux:
    # Copy right physical flux to result
    movsd [rbp-320], [rbp-280]
    movsd [rbp-328], [rbp-288]
    movsd [rbp-336], [rbp-296]
    movsd [rbp-344], [rbp-304]
    movsd [rbp-352], [rbp-312]
    jmp .store_flux

    .hllc_hlle:
    # HLLE solver
    # Check if SL > 0
    movsd xmm14, [rbp-80]    # SL
    xorpd xmm15, xmm15
    ucomisd xmm15, xmm14
    ja .hllc_sl_pos          # if SL > 0, flux = left physical flux

    # Check if SR < 0
    movsd xmm14, [rbp-88]    # SR
    ucomisd xmm15, xmm14
    ja .hllc_sr_neg          # if SR < 0, flux = right physical flux

    # Otherwise, compute HLLE flux
    # (SR * left flux - SL * right flux + SR * SL * (right conserved - left conserved)) / (SR - SL)

    # SR - SL
    movsd xmm14, [rbp-88]    # SR
    movsd xmm15, [rbp-80]    # SL
    subsd xmm14, xmm15       # SR - SL
    movsd [rbp-160], xmm14   # save SR - SL

    # SR * SL
    movsd xmm14, [rbp-88]    # SR
    mulsd xmm14, [rbp-80]    # SL
    movsd [rbp-168], xmm14   # save SR * SL

    # Component 0: (SR * flux_L[0] - SL * flux_R[0] + SR*SL * (cons_R[0] - cons_L[0])) / (SR - SL)
    movsd xmm14, [rbp-88]    # SR
    movsd xmm15, [rbp-240]   # flux_L[0]
    mulsd xmm14, xmm15       # SR * flux_L[0]
    movsd xmm15, [rbp-80]    # SL
    movsd xmm10, [rbp-280]   # flux_R[0]
    mulsd xmm15, xmm10       # SL * flux_R[0]
    subsd xmm14, xmm15       # SR*flux_L[0] - SL*flux_R[0]
    movsd xmm15, [rbp-224]   # rho_R
    movsd xmm10, [rbp-184]   # rho_L
    subsd xmm15, xmm10       # rho_R - rho_L
    movsd xmm10, [rbp-168]   # SR*SL
    mulsd xmm15, xmm10       # SR*SL*(rho_R - rho_L)
    addsd xmm14, xmm15
    divsd xmm14, [rbp-160]   # / (SR - SL)
    movsd [rbp-320], xmm14

    # Component 1: (SR * flux_L[1] - SL * flux_R[1] + SR*SL * (cons_R[1] - cons_L[1])) / (SR - SL)
    movsd xmm14, [rbp-88]    # SR
    movsd xmm15, [rbp-248]   # flux_L[1]
    mulsd xmm14, xmm15
    movsd xmm15, [rbp-80]    # SL
    movsd xmm10, [rbp-288]   # flux_R[1]
    mulsd xmm15, xmm10
    subsd xmm14, xmm15
    movsd xmm15, [rbp-200]   # rho_R*u_R
    movsd xmm10, [rbp-160]   # rho_L*u_L
    subsd xmm15, xmm10
    movsd xmm10, [rbp-168]   # SR*SL
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    divsd xmm14, [rbp-160]
    movsd [rbp-328], xmm14

    # Component 2: (SR * flux_L[2] - SL * flux_R[2] + SR*SL * (cons_R[2] - cons_L[2])) / (SR - SL)
    movsd xmm14, [rbp-88]    # SR
    movsd xmm15, [rbp-256]   # flux_L[2]
    mulsd xmm14, xmm15
    movsd xmm15, [rbp-80]    # SL
    movsd xmm10, [rbp-296]   # flux_R[2]
    mulsd xmm15, xmm10
    subsd xmm14, xmm15
    movsd xmm15, [rbp-208]   # rho_R*v_R
    movsd xmm10, [rbp-168]   # rho_L*v_L
    subsd xmm15, xmm10
    movsd xmm10, [rbp-168]   # SR*SL
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    divsd xmm14, [rbp-160]
    movsd [rbp-336], xmm14

    # Component 3: (SR * flux_L[3] - SL * flux_R[3] + SR*SL * (cons_R[3] - cons_L[3])) / (SR - SL)
    movsd xmm14, [rbp-88]    # SR
    movsd xmm15, [rbp-264]   # flux_L[3]
    mulsd xmm14, xmm15
    movsd xmm15, [rbp-80]    # SL
    movsd xmm10, [rbp-304]   # flux_R[3]
    mulsd xmm15, xmm10
    subsd xmm14, xmm15
    movsd xmm15, [rbp-216]   # rho_R*w_R
    movsd xmm10, [rbp-176]   # rho_L*w_L
    subsd xmm15, xmm10
    movsd xmm10, [rbp-168]   # SR*SL
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    divsd xmm14, [rbp-160]
    movsd [rbp-344], xmm14

    # Component 4: (SR * flux_L[4] - SL * flux_R[4] + SR*SL * (cons_R[4] - cons_L[4])) / (SR - SL)
    movsd xmm14, [rbp-88]    # SR
    movsd xmm15, [rbp-272]   # flux_L[4]
    mulsd xmm14, xmm15
    movsd xmm15, [rbp-80]    # SL
    movsd xmm10, [rbp-312]   # flux_R[4]
    mulsd xmm15, xmm10
    subsd xmm14, xmm15
    movsd xmm15, [rbp-104]   # E_R
    movsd xmm10, [rbp-96]    # E_L
    subsd xmm15, xmm10
    movsd xmm10, [rbp-168]   # SR*SL
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    divsd xmm14, [rbp-160]
    movsd [rbp-352], xmm14

    jmp .store_flux

    .hllc_sl_pos:
    # SL > 0, flux = left physical flux
    jmp .copy_left_flux

    .hllc_sr_neg:
    # SR < 0, flux = right physical flux
    jmp .copy_right_flux

    .store_flux:
    # Store results to flux array
    mov r12, [rbp-56]      # flux
    lea r13, [r12 + r11*40]  # flux + f*40
    movsd [r13], [rbp-320]
    movsd [r13+8], [rbp-328]
    movsd [r13+16], [rbp-336]
    movsd [r13+24], [rbp-344]
    movsd [r13+32], [rbp-352]

    .next:
    inc r11
    jmp .loop

    .done:
    add rsp, 320
    pop r9
    pop r8
    pop rcx
    pop rdx
    pop rsi
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .section .note.GNU-stack,"",@progbits
