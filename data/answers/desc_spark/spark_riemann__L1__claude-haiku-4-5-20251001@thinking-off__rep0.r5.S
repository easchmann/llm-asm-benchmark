.globl spark_riemann
.text

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    and $-16, %rsp
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = qm
    mov %rdx, %r14          # r14 = qp
    mov %rcx, %r15          # r15 = shock
    mov %r8, %rbx           # rbx = hybrid
    movsd %xmm0, -8(%rbp)   # tiny on stack
    mov %r9, %r10           # r10 = flux pointer
    
    xor %r11d, %r11d        # r11 = face counter (f)
    
.loop_faces:
    cmp %r12, %r11
    jg .done
    
    # Load L state from qp[7*(i+1)] where i = f-1, so 7*f
    mov %r11, %rax
    imul $56, %rax          # 7 doubles * 8 bytes = 56 bytes
    
    movsd 0(%r14, %rax), %xmm1    # rho_L
    movsd 8(%r14, %rax), %xmm2    # u_L
    movsd 16(%r14, %rax), %xmm3   # v_L
    movsd 24(%r14, %rax), %xmm4   # w_L
    movsd 32(%r14, %rax), %xmm5   # p_L
    movsd 40(%r14, %rax), %xmm6   # gamma_L
    movsd 48(%r14, %rax), %xmm7   # re_L
    
    # Load R state from qm[7*(i+1)] where i = f, so 7*(f+1)
    mov %r11, %rcx
    add $1, %rcx
    imul $56, %rcx
    
    movsd 0(%r13, %rcx), %xmm8    # rho_R
    movsd 8(%r13, %rcx), %xmm9    # u_R
    movsd 16(%r13, %rcx), %xmm10  # v_R
    movsd 24(%r13, %rcx), %xmm11  # w_R
    movsd 32(%r13, %rcx), %xmm12  # p_R
    movsd 40(%r13, %rcx), %xmm13  # gamma_R
    movsd 48(%r13, %rcx), %xmm14  # re_R
    
    # Check for tiny values: if any of rho_L, rho_R, p_L, p_R is in (0, tiny)
    movsd -8(%rbp), %xmm0   # tiny
    xorpd %xmm15, %xmm15    # 0.0
    
    xor %eax, %eax          # flag for tiny check
    
    # Check if 0 < rho_L < tiny
    comisd %xmm15, %xmm1
    jbe .skip_check_rho_l
    comisd %xmm1, %xmm0
    jbe .skip_check_rho_l
    mov $1, %eax
.skip_check_rho_l:
    
    cmp $1, %eax
    je .set_flux_zero
    
    # Check if 0 < rho_R < tiny
    comisd %xmm15, %xmm8
    jbe .skip_check_rho_r
    comisd %xmm8, %xmm0
    jbe .skip_check_rho_r
    mov $1, %eax
.skip_check_rho_r:
    
    cmp $1, %eax
    je .set_flux_zero
    
    # Check if 0 < p_L < tiny
    comisd %xmm15, %xmm5
    jbe .skip_check_p_l
    comisd %xmm5, %xmm0
    jbe .skip_check_p_l
    mov $1, %eax
.skip_check_p_l:
    
    cmp $1, %eax
    je .set_flux_zero
    
    # Check if 0 < p_R < tiny
    comisd %xmm15, %xmm12
    jbe .skip_check_p_r
    comisd %xmm12, %xmm0
    jbe .skip_check_p_r
    mov $1, %eax
.skip_check_p_r:
    
    cmp $1, %eax
    je .set_flux_zero
    
    jmp .compute_flux_main
    
.set_flux_zero:
    mov %r11, %rax
    imul $40, %rax          # 5 * 8 bytes
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r10, %rax)
    movsd %xmm0, 8(%r10, %rax)
    movsd %xmm0, 16(%r10, %rax)
    movsd %xmm0, 24(%r10, %rax)
    movsd %xmm0, 32(%r10, %rax)
    jmp .next_face
    
.compute_flux_main:
    # Allocate space for all needed values on stack
    sub $240, %rsp
    and $-16, %rsp
    
    # Offset map (from rsp):
    # 0-48:    rho_L, u_L, v_L, w_L, p_L, gamma_L, re_L
    # 56-104:  rho_R, u_R, v_R, w_R, p_R, gamma_R, re_R
    # 112-136: c_L, c_R, SL, SR, qs, ps, S
    # 160-192: E_L, E_R, (reserved)
    # 200-232: F_L[5], F_R[5]
    
    movsd %xmm1, 0(%rsp)    # rho_L
    movsd %xmm2, 8(%rsp)    # u_L
    movsd %xmm3, 16(%rsp)   # v_L
    movsd %xmm4, 24(%rsp)   # w_L
    movsd %xmm5, 32(%rsp)   # p_L
    movsd %xmm6, 40(%rsp)   # gamma_L
    movsd %xmm7, 48(%rsp)   # re_L
    
    movsd %xmm8, 56(%rsp)   # rho_R
    movsd %xmm9, 64(%rsp)   # u_R
    movsd %xmm10, 72(%rsp)  # v_R
    movsd %xmm11, 80(%rsp)  # w_R
    movsd %xmm12, 88(%rsp)  # p_R
    movsd %xmm13, 96(%rsp)  # gamma_R
    movsd %xmm14, 104(%rsp) # re_R
    
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)
    
    # Compute c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 96(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd 8(%rsp), %xmm0
    subsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd 120(%rsp), %xmm1
    comisd %xmm1, %xmm0
    ja .use_xmm1_sl
    movsd %xmm0, 128(%rsp)
    jmp .sl_done2
.use_xmm1_sl:
    movsd %xmm1, 128(%rsp)
.sl_done2:
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm0
    addsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 120(%rsp), %xmm1
    comisd %xmm1, %xmm0
    ja .use_xmm0_sr
    movsd %xmm1, 136(%rsp)
    jmp .sr_done2
.use_xmm0_sr:
    movsd %xmm0, 136(%rsp)
.sr_done2:
    
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rsp), %xmm0
    # Multiply by 0.5 using divide by 2
    movsd 8(%rsp), %xmm1    # reuse: load something convenient
    mov $0x3fe0000000000000, %rax  # double 0.5 as bit pattern
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    
    # Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 56(%rsp), %xmm0
    mov $0x3fe0000000000000, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    
    # Compute F_L components
    # F_L[0] = rho_L * u_L
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    
    # F_L[1] = rho_L * u_L * u_L + p_L
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    # F_L[2] = rho_L * u_L * v_L
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    
    # F_L[3] = rho_L * u_L * w_L
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    
    # F_L[4] = (E_L + p_L) * u_L
    movsd 160(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    
    # Compute F_R components
    # F_R[0] = rho_R * u_R
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    
    # F_R[1] = rho_R * u_R * u_R + p_R
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    
    # F_R[2] = rho_R * u_R * v_R
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    
    # F_R[3] = rho_R * u_R * w_R
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    
    # F_R[4] = (E_R + p_R) * u_R
    movsd 168(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    
    # Check hybrid and shock
    cmp $0, %rbx
    je .use_hllc_method
    
    mov %r11, %rax
    mov 0(%r15, %rax, 8), %eax
    cmp $0, %eax
    jne .use_hlle_method
    
    mov %r11, %rax
    mov 8(%r15, %rax, 8), %eax
    cmp $0, %eax
    je .use_hllc_method
    
.use_hlle_method:
    # HLLE flux
    movsd 128(%rsp), %xmm0  # SL
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    jbe .hlle_check_sr
    
    # SL >= 0: F = F_L
    mov %r11, %rax
    imul $40, %rax
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%r10, %rax)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%r10, %rax)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%r10, %rax)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%r10, %rax)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%r10, %rax)
    jmp .face_done
    
.hlle_check_sr:
    movsd 136(%rsp), %xmm0  # SR
    xorpd %xmm15, %xmm15
    comisd %xmm0, %xmm15
    jae .hlle_general
    
    # SR < 0: F = F_R
    mov %r11, %rax
    imul $40, %rax
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 0(%r10, %rax)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 8(%r10, %rax)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 16(%r10, %rax)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 24(%r10, %rax)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 32(%r10, %rax)
    jmp .face_done
    
.hlle_general:
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd 128(%rsp), %xmm14 # SL
    movsd 136(%rsp), %xmm15 # SR
    
    mov %r11, %rax
    imul $40, %rax
    
    # Component 0: mass
    movsd %xmm15, %xmm0
    mulsd 200(%rsp), %xmm0  # SR*F_L[0]
    movsd %xmm14, %xmm1
    mulsd 240(%rsp), %xmm1  # SL*F_R[0]
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1     # SR*SL
    movsd 56(%rsp), %xmm2
    subsd 0(%rsp), %xmm2    # rho_R - rho_L
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm15, %xmm1
    subsd %xmm14, %xmm1     # SR - SL
    divsd %xmm1, %xmm0
    movsd %xmm0, 0(%r10, %rax)
    
    # Component 1: x-momentum
    movsd %xmm15, %xmm0
    mulsd 208(%rsp), %xmm0
    movsd %xmm14, %xmm1
    mulsd 248(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 64(%rsp), %xmm2
    mulsd 56(%rsp), %xmm2
    movsd 8(%rsp), %xmm3
    mulsd 0(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm15, %xmm1
    subsd %xmm14, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%r10, %rax)
    
    # Component 2: y-momentum
    movsd %xmm15, %xmm0
    mulsd 216(%rsp), %xmm0
    movsd %xmm14, %xmm1
    mulsd 256(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 72(%rsp), %xmm2
    mulsd 56(%rsp), %xmm2
    movsd 16(%rsp), %xmm3
    mulsd 0(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm15, %xmm1
    subsd %xmm14, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 16(%r10, %rax)
    
    # Component 3: z-momentum
    movsd %xmm15, %xmm0
    mulsd 224(%rsp), %xmm0
    movsd %xmm14, %xmm1
    mulsd 264(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 80(%rsp), %xmm2
    mulsd 56(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd 0(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm15, %xmm1
    subsd %xmm14, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 24(%r10, %rax)
    
    # Component 4: energy
    movsd %xmm15, %xmm0
    mulsd 232(%rsp), %xmm0
    movsd %xmm14, %xmm1
    mulsd 272(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 168(%rsp), %xmm2
    subsd 160(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm15, %xmm1
    subsd %xmm14, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 32(%r10, %rax)
    
    jmp .face_done
    
.use_hllc_method:
    # HLLC flux
    movsd 128(%rsp), %xmm0  # SL
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    jbe .hllc_sl_not_positive
    
    # SL >= 0: F = F_L
    mov %r11, %rax
    imul $40, %rax
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%r10, %rax)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%r10, %rax)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%r10, %rax)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%r10, %rax)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%r10, %rax)
    jmp .face_done
    
.hllc_sl_not_positive:
    # SL < 0: compute HLLC
    # qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    
    movsd 136(%rsp), %xmm0  # SR
    movsd 64(%rsp), %xmm1   # u_R
    subsd %xmm1, %xmm0      # SR - u_R
    
    movsd 128(%rsp), %xmm1  # SL
    movsd 8(%rsp), %xmm2    # u_L
    subsd %xmm2, %xmm1      # SL - u_L
    
    movsd 56(%rsp), %xmm2   # rho_R
    movsd 0(%rsp), %xmm3    # rho_L
    
    # numerator = rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R
    movsd 64(%rsp), %xmm4   # u_R
    mulsd %xmm2, %xmm4      # rho_R * u_R
    mulsd %xmm0, %xmm4      # * (SR - u_R)
    
    movsd 8(%rsp), %xmm5    # u_L
    mulsd %xmm3, %xmm5      # rho_L * u_L
    mulsd %xmm1, %xmm5      # * (SL - u_L)
    
    subsd %xmm5, %xmm4      # rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
    movsd 32(%rsp), %xmm5   # p_L
    addsd %xmm5, %xmm4
    movsd 88(%rsp), %xmm5   # p_R
    subsd %xmm5, %xmm4      # numerator
    
    # denominator = rho_R*(SR-u_R) - rho_L*(SL-u_L)
    movsd %xmm0, %xmm5      # SR - u_R
    mulsd %xmm2, %xmm5      # rho_R * (SR - u_R)
    
    movsd %xmm1, %xmm6      # SL - u_L
    mulsd %xmm3, %xmm6      # rho_L * (SL - u_L)
    
    subsd %xmm6, %xmm5      # denominator
    
    # qs = numerator / denominator
    movsd %xmm4, %xmm6
    divsd %xmm5, %xmm6      # qs
    movsd %xmm6, 144(%rsp)  # Store qs
    
    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd %xmm1, %xmm6      # SL - u_L
    mulsd %xmm3, %xmm6      # rho_L * (SL - u_L)
    movsd 144(%rsp), %xmm7  # qs
    subsd 8(%rsp), %xmm7    # qs - u_L
    mulsd %xmm7, %xmm6
    addsd 32(%rsp), %xmm6   # + p_L
    movsd %xmm6, 152(%rsp)  # Store ps
    
    # Check qs >= 0
    movsd 144(%rsp), %xmm7
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm7
    jbe .hllc_qs_negative
    
    # qs >= 0: use K=L, S=SL
    movsd 128(%rsp), %xmm7  # SL -> S
    movsd %xmm7, 176(%rsp)  # Store S
    mov $0, %eax            # K = L
    jmp .hllc_star_state
    
.hllc_qs_negative:
    # Check SR >= 0
    movsd 136(%rsp), %xmm7
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm7
    jae .hllc_sr_positive
    
    # SR < 0: F = F_R
    mov %r11, %rax
    imul $40, %rax
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 0(%r10, %rax)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 8(%r10, %rax)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 16(%r10, %rax)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 24(%r10, %rax)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 32(%r10, %rax)
    jmp .face_done
    
.hllc_sr_positive:
    # SR >= 0: use K=R, S=SR
    movsd 136(%rsp), %xmm7  # SR -> S
    movsd %xmm7, 176(%rsp)  # Store S
    mov $1, %eax            # K = R
    
.hllc_star_state:
    # d = S - qs
    movsd 176(%rsp), %xmm0  # S
    subsd 144(%rsp), %xmm0  # S - qs
    movsd %xmm0, 184(%rsp)  # d
    
    mov %r11, %rax
    imul $40, %rax
    
    cmp $0, %eax
    je .hllc_left_k
    
    # K = R: F = F_R + S*(Us - U_R)
    mov $0x3fe0000000000000, %rcx  # 0.5
    movq %rcx, %xmm0
    
    # rho_star = rho_R * (SR - u_R) / d
    movsd 136(%rsp), %xmm1  # SR
    subsd 64(%rsp), %xmm1   # SR - u_R
    mulsd 56(%rsp), %xmm1   # * rho_R
    divsd 184(%rsp), %xmm1  # / d
    
    # F[0] = F_R[0] + S * (rho_star - rho_R)
    movsd 176(%rsp), %xmm2  # S
    movsd %xmm1, %xmm3
    subsd 56(%rsp), %xmm3   # rho_star - rho_R
    mulsd %xmm2, %xmm3      # S * (rho_star - rho_R)
    addsd 240(%rsp), %xmm3  # + F_R[0]
    movsd %xmm3, 0(%r10, %rax)
    
    # F[1] = rho_star * qs * qs + ps
    movsd 144(%rsp), %xmm3  # qs
    mulsd %xmm3, %xmm3      # qs^2
    mulsd %xmm1, %xmm3      # rho_star * qs^2
    addsd 152(%rsp), %xmm3  # + ps
    movsd %xmm3, 8(%r10, %rax)
    
    # F[2] = rho_star * v_R * qs
    movsd %xmm1, %xmm3
    mulsd 72(%rsp), %xmm3   # rho_star * v_R
    mulsd 144(%rsp), %xmm3  # * qs
    movsd %xmm3, 16(%r10, %rax)
    
    # F[3] = rho_star * w_R * qs
    movsd %xmm1, %xmm3
    mulsd 80(%rsp), %xmm3   # rho_star * w_R
    mulsd 144(%rsp), %xmm3  # * qs
    movsd %xmm3, 24(%r10, %rax)
    
    # F[4] = E_R * (rho_star/rho_R) + (ps*qs - p_R*u_R) * ((S-u_R)/d)
    movsd 168(%rsp), %xmm3  # E_R
    movsd %xmm1, %xmm2
    divsd 56(%rsp), %xmm2   # rho_star / rho_R
    mulsd %xmm2, %xmm3      # E_R * (rho_star/rho_R)
    
    movsd 152(%rsp), %xmm2  # ps
    mulsd 144(%rsp), %xmm2  # * qs
    movsd 88(%rsp), %xmm4   # p_R
    movsd 64(%rsp), %xmm5   # u_R
    mulsd %xmm5, %xmm4      # p_R * u_R
    subsd %xmm4, %xmm2      # ps*qs - p_R*u_R
    
    movsd 136(%rsp), %xmm4  # SR
    subsd 64(%rsp), %xmm4   # SR - u_R
    divsd 184(%rsp), %xmm4  # / d
    mulsd %xmm4, %xmm2      # * ((SR-u_R)/d)
    
    addsd %xmm2, %xmm3      # F[4]
    movsd %xmm3, 32(%r10, %rax)
    
    jmp .face_done
    
.hllc_left_k:
    # K = L: F = F_L + S*(Us - U_L)
    
    # rho_star = rho_L * (SL - u_L) / d
    movsd 128(%rsp), %xmm1  # SL
    subsd 8(%rsp), %xmm1    # SL - u_L
    mulsd 0(%rsp), %xmm1    # * rho_L
    divsd 184(%rsp), %xmm1  # / d
    
    # F[0] = F_L[0] + S * (rho_star - rho_L)
    movsd 176(%rsp), %xmm2  # S
    movsd %xmm1, %xmm3
    subsd 0(%rsp), %xmm3    # rho_star - rho_L
    mulsd %xmm2, %xmm3      # S * (rho_star - rho_L)
    addsd 200(%rsp), %xmm3  # + F_L[0]
    movsd %xmm3, 0(%r10, %rax)
    
    # F[1] = rho_star * qs * qs + ps
    movsd 144(%rsp), %xmm3  # qs
    mulsd %xmm3, %xmm3      # qs^2
    mulsd %xmm1, %xmm3      # rho_star * qs^2
    addsd 152(%rsp), %xmm3  # + ps
    movsd %xmm3, 8(%r10, %rax)
    
    # F[2] = rho_star * v_L * qs
    movsd %xmm1, %xmm3
    mulsd 16(%rsp), %xmm3   # rho_star * v_L
    mulsd 144(%rsp), %xmm3  # * qs
    movsd %xmm3, 16(%r10, %rax)
    
    # F[3] = rho_star * w_L * qs
    movsd %xmm1, %xmm3
    mulsd 24(%rsp), %xmm3   # rho_star * w_L
    mulsd 144(%rsp), %xmm3  # * qs
    movsd %xmm3, 24(%r10, %rax)
    
    # F[4] = E_L * (rho_star/rho_L) + (ps*qs - p_L*u_L) * ((SL-u_L)/d)
    movsd 160(%rsp), %xmm3  # E_L
    movsd %xmm1, %xmm2
    divsd 0(%rsp), %xmm2    # rho_star / rho_L
    mulsd %xmm2, %xmm3      # E_L * (rho_star/rho_L)
    
    movsd 152(%rsp), %xmm2  # ps
    movsd 144(%rsp), %xmm4  # qs
    mulsd %xmm4, %xmm2      # ps * qs
    movsd 32(%rsp), %xmm4   # p_L
    movsd 8(%rsp), %xmm5    # u_L
    mulsd %xmm5, %xmm4      # p_L * u_L
    subsd %xmm4, %xmm2      # ps*qs - p_L*u_L
    
    movsd 128(%rsp), %xmm4  # SL
    subsd 8(%rsp), %xmm4    # SL - u_L
    divsd 184(%rsp), %xmm4  # / d
    mulsd %xmm4, %xmm2      # * ((SL-u_L)/d)
    
    addsd %xmm2, %xmm3      # F[4]
    movsd %xmm3, 32(%r10, %rax)
    
.face_done:
    add $240, %rsp
    
.next_face:
    inc %r11
    cmp %r12, %r11
    jle .loop_faces
    
.done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
