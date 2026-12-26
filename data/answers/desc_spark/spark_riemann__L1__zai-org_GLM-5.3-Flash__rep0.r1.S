# ---------------------------------------------------------------------------
# spark_riemann
#
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# Hybrid HLLE / HLLC approximate Riemann solver.
# GNU assembler, AT&T syntax, x86-64 System V ABI.
#
# Register map on entry:
#   rdi  = n                      rsi  = qm
#   rdx  = qp                     rcx  = shock
#   r8   = hybrid                 xmm0 = tiny
#   r9   = flux
#
# State layout (per cell, 7 doubles): rho, u, v, w, p, gamma, re
#   left  state of face f = qp  of cell f-1  -> qp  + 7*f
#   right state of face f = qm  of cell f    -> qm  + 7*(f+1)
#
# Stack frame:
#   F_L[5] @   0..39    F_R[5] @  40..79
#   U_L[5] @  80..119   U_R[5] @ 120..159
#   tiny   @ 160
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl spark_riemann
    .type  spark_riemann, @function

spark_riemann:
    pushq %rbx                     # keep stack 16-byte aligned
    leaq  1(%rdi), %rdi            # number of faces = n + 1
    movq  %rdx, %r10               # r10 = left-state base  = qp + 7*f        (f=0)
    leaq  56(%rsi), %r11           # r11 = right-state base = qm + 7*(f+1)    (f=0)
    subq  $176, %rsp               # frame: F_L[5]@0, F_R[5]@40, U_L[5]@80, U_R[5]@120, tiny@160
    vmovsd %xmm0, 160(%rsp)        # save tiny for the per-face check

.Lface_loop:
    # ------------------------------------------------------------------
    # If any of rho_L, rho_R, p_L, p_R satisfies 0 < x < tiny -> zero flux
    # ------------------------------------------------------------------
    vpxor  %xmm0, %xmm0, %xmm0
    vmovddup 160(%rsp), %xmm14     # both lanes = tiny
    vmovsd (%r10), %xmm1
    vmovhpd 32(%r10), %xmm1, %xmm1 # xmm1 = {rho_L, p_L}
    vmovsd (%r11), %xmm2
    vmovhpd 32(%r11), %xmm2, %xmm2 # xmm2 = {rho_R, p_R}
    vcmpltpd %xmm14, %xmm1, %xmm3  # x_L <  tiny
    vcmpltpd %xmm1, %xmm0, %xmm4   # 0   <  x_L
    vpand  %xmm4, %xmm3, %xmm3
    vcmpltpd %xmm14, %xmm2, %xmm5  # x_R <  tiny
    vcmpltpd %xmm2, %xmm0, %xmm6   # 0   <  x_R
    vpand  %xmm6, %xmm5, %xmm5
    vpor   %xmm5, %xmm3, %xmm3
    vmovmskpd %xmm3, %eax
    testl  %eax, %eax
    jnz    .Lzero_flux

    # ------------------------------------------------------------------
    # c_K = sqrt(gamma_K * p_K / rho_K)
    # SL  = min(u_L - c_L, u_R - c_R)
    # SR  = max(u_L + c_L, u_R + c_R)
    # ------------------------------------------------------------------
    vmovsd 8(%r10), %xmm0          # u_L
    vmovsd 8(%r11), %xmm1          # u_R
    vmovsd 40(%r10), %xmm2         # gamma_L
    vmulsd 32(%r10), %xmm2, %xmm2  # gamma_L * p_L
    vdivsd (%r10), %xmm2, %xmm2    # / rho_L
    vsqrtsd %xmm2, %xmm2, %xmm2    # c_L
    vmovsd 40(%r11), %xmm3         # gamma_R
    vmulsd 32(%r11), %xmm3, %xmm3
    vdivsd (%r11), %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm3    # c_R
    vsubsd %xmm2, %xmm0, %xmm4     # u_L - c_L
    vsubsd %xmm3, %xmm1, %xmm5     # u_R - c_R
    vminsd %xmm5, %xmm4, %xmm14    # SL
    vaddsd %xmm2, %xmm0, %xmm4     # u_L + c_L
    vaddsd %xmm3, %xmm1, %xmm5     # u_R + c_R
    vmaxsd %xmm5, %xmm4, %xmm15    # SR

    # ------------------------------------------------------------------
    # Left side (r10): conserved state U_L and flux F_L
    # ------------------------------------------------------------------
    vmovsd (%r10), %xmm0           # rho_L
    vmulsd 8(%r10), %xmm0, %xmm1   # rho_L * u_L
    vmovsd %xmm0, 80(%rsp)         # U_L[0]
    vmovsd %xmm1, 88(%rsp)         # U_L[1]
    vmovsd %xmm1, 0(%rsp)          # F_L[0]
    vmulsd 8(%r10), %xmm1, %xmm2   # (rho*u)*u
    vaddsd 32(%r10), %xmm2, %xmm2  # + p
    vmovsd %xmm2, 8(%rsp)          # F_L[1]
    vmulsd 16(%r10), %xmm0, %xmm2  # rho*v
    vmovsd %xmm2, 96(%rsp)         # U_L[2]
    vmulsd 16(%r10), %xmm1, %xmm2  # (rho*u)*v
    vmovsd %xmm2, 16(%rsp)         # F_L[2]
    vmulsd 24(%r10), %xmm0, %xmm2  # rho*w
    vmovsd %xmm2, 104(%rsp)        # U_L[3]
    vmulsd 24(%r10), %xmm1, %xmm2  # (rho*u)*w
    vmovsd %xmm2, 24(%rsp)         # F_L[3]
    vmovsd 8(%r10), %xmm2          # u
    vmulsd 8(%r10), %xmm2, %xmm2   # u^2
    vmovsd 16(%r10), %xmm3         # v
    vmulsd 16(%r10), %xmm3, %xmm3  # v^2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd 24(%r10), %xmm3         # w
    vmulsd 24(%r10), %xmm3, %xmm3  # w^2
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd .Lhalf(%rip), %xmm2, %xmm2
    vmulsd (%r10), %xmm2, %xmm2    # 0.5 * rho * (u^2+v^2+w^2)
    vaddsd 48(%r10), %xmm2, %xmm2  # + re  -> E_L
    vmovsd %xmm2, 112(%rsp)        # U_L[4]
    vaddsd 32(%r10), %xmm2, %xmm3  # E + p
    vmulsd 8(%r10), %xmm3, %xmm3   # * u
    vmovsd %xmm3, 32(%rsp)         # F_L[4]

    # ------------------------------------------------------------------
    # Right side (r11): conserved state U_R and flux F_R
    # ------------------------------------------------------------------
    vmovsd (%r11), %xmm0           # rho_R
    vmulsd 8(%r11), %xmm0, %xmm1   # rho_R * u_R
    vmovsd %xmm0, 120(%rsp)        # U_R[0]
    vmovsd %xmm1, 128(%rsp)        # U_R[1]
    vmovsd %xmm1, 40(%rsp)         # F_R[0]
    vmulsd 8(%r11), %xmm1, %xmm2
    vaddsd 32(%r11), %xmm2, %xmm2
    vmovsd %xmm2, 48(%rsp)         # F_R[1]
    vmulsd 16(%r11), %xmm0, %xmm2
    vmovsd %xmm2, 136(%rsp)        # U_R[2]
    vmulsd 16(%r11), %xmm1, %xmm2
    vmovsd %xmm2, 56(%rsp)         # F_R[2]
    vmulsd 24(%r11), %xmm0, %xmm2
    vmovsd %xmm2, 144(%rsp)        # U_R[3]
    vmulsd 24(%r11), %xmm1, %xmm2
    vmovsd %xmm2, 64(%rsp)         # F_R[3]
    vmovsd 8(%r11), %xmm2
    vmulsd 8(%r11), %xmm2, %xmm2   # u^2
    vmovsd 16(%r11), %xmm3
    vmulsd 16(%r11), %xmm3, %xmm3  # v^2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd 24(%r11), %xmm3
    vmulsd 24(%r11), %xmm3, %xmm3  # w^2
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd .Lhalf(%rip), %xmm2, %xmm2
    vmulsd (%r11), %xmm2, %xmm2
    vaddsd 48(%r11), %xmm2, %xmm2  # + re -> E_R
    vmovsd %xmm2, 152(%rsp)        # U_R[4]
    vaddsd 32(%r11), %xmm2, %xmm3  # E + p
    vmulsd 8(%r11), %xmm3, %xmm3   # * u
    vmovsd %xmm3, 72(%rsp)         # F_R[4]

    # ------------------------------------------------------------------
    # Solver selection: HLLE if hybrid != 0 and (shock[f] | shock[f+1])
    # ------------------------------------------------------------------
    movq  (%rcx), %rax             # shock flag of cell f-1
    orq   8(%rcx), %rax            # shock flag of cell f
    testq %r8, %r8
    je    .Lhllc
    testq %rax, %rax
    jne   .Lhlle
    # fall through: HLLC

    # ==================================================================
    # HLLC
    # ==================================================================
.Lhllc:
    vpxor  %xmm0, %xmm0, %xmm0
    vcomisd %xmm14, %xmm0          # 0 vs SL
    ja     .Lhllc_qs               # SL < 0 -> compute star state
    jmp    .Lcopy_FL               # SL >= 0 -> F = F_L

.Lhllc_qs:
    vsubsd 8(%r11), %xmm15, %xmm0  # SR - u_R
    vmulsd (%r11), %xmm0, %xmm1    # rho_R*(SR-u_R)
    vmovsd 8(%r11), %xmm2          # u_R
    vmulsd (%r11), %xmm2, %xmm2    # rho_R*u_R
    vmulsd %xmm0, %xmm2, %xmm2     # rho_R*u_R*(SR-u_R)
    vsubsd 8(%r10), %xmm14, %xmm3  # SL - u_L
    vmulsd (%r10), %xmm3, %xmm4    # rho_L*(SL-u_L)
    vmovsd 8(%r10), %xmm5          # u_L
    vmulsd (%r10), %xmm5, %xmm5    # rho_L*u_L
    vmulsd %xmm3, %xmm5, %xmm5     # rho_L*u_L*(SL-u_L)
    vsubsd %xmm5, %xmm2, %xmm6     # term1 - term2
    vaddsd 32(%r10), %xmm6, %xmm6  # + p_L
    vsubsd 32(%r11), %xmm6, %xmm6  # - p_R    -> numerator
    vsubsd %xmm4, %xmm1, %xmm7     # denominator
    vdivsd %xmm7, %xmm6, %xmm8     # qs
    vsubsd 8(%r10), %xmm8, %xmm9   # qs - u_L
    vmulsd %xmm4, %xmm9, %xmm9     # rho_L*(SL-u_L)*(qs-u_L)
    vaddsd 32(%r10), %xmm9, %xmm9  # ps
    # select contact-side K
    vpxor  %xmm0, %xmm0, %xmm0
    vcomisd %xmm8, %xmm0           # 0 vs qs
    ja     .Lsr_check              # qs < 0
    xorl   %ebx, %ebx              # K = L (F/U base offset 0)
    movq   %r10, %rdx              # rdx = K-state pointer
    vmovapd %xmm14, %xmm13         # S = SL
    jmp    .Lstar
.Lsr_check:
    vcomisd %xmm15, %xmm0          # 0 vs SR
    ja     .Lcopy_FR               # SR < 0 -> F = F_R
    movl   $40, %ebx               # K = R (F/U base offset 40)
    movq   %r11, %rdx
    vmovapd %xmm15, %xmm13         # S = SR
    # fall through
.Lstar:
    vsubsd %xmm8, %xmm13, %xmm12   # d = S - qs
    vsubsd 8(%rdx), %xmm13, %xmm11 # t = S - u_K
    vmulsd (%rdx), %xmm11, %xmm1   # rho_K * t
    vdivsd %xmm12, %xmm1, %xmm1    # B = rho_K*(S-u_K)/d  (= Us[0])
    # flux[0] = F_K0 + S*(Us0 - U_K0)
    vsubsd 80(%rsp,%rbx,1), %xmm1, %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vaddsd (%rsp,%rbx,1), %xmm0, %xmm0
    vmovsd %xmm0, 0(%r9)
    # flux[1] = F_K1 + S*(Us1 - U_K1),  Us1 = B*qs
    vmulsd %xmm8, %xmm1, %xmm0
    vsubsd 88(%rsp,%rbx,1), %xmm0, %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vaddsd 8(%rsp,%rbx,1), %xmm0, %xmm0
    vmovsd %xmm0, 8(%r9)
    # flux[2] = F_K2 + S*(Us2 - U_K2),  Us2 = ((rho*v)*t)/d,  U2 = rho*v
    vmovsd (%rdx), %xmm2
    vmulsd 16(%rdx), %xmm2, %xmm2
    vmulsd %xmm11, %xmm2, %xmm3
    vdivsd %xmm12, %xmm3, %xmm3
    vsubsd %xmm2, %xmm3, %xmm3
    vmulsd %xmm13, %xmm3, %xmm3
    vaddsd 16(%rsp,%rbx,1), %xmm3, %xmm3
    vmovsd %xmm3, 16(%r9)
    # flux[3] = F_K3 + S*(Us3 - U_K3),  Us3 = ((rho*w)*t)/d,  U3 = rho*w
    vmovsd (%rdx), %xmm2
    vmulsd 24(%rdx), %xmm2, %xmm2
    vmulsd %xmm11, %xmm2, %xmm3
    vdivsd %xmm12, %xmm3, %xmm3
    vsubsd %xmm2, %xmm3, %xmm3
    vmulsd %xmm13, %xmm3, %xmm3
    vaddsd 24(%rsp,%rbx,1), %xmm3, %xmm3
    vmovsd %xmm3, 24(%r9)
    # flux[4] = F_K4 + S*(Us4 - U_K4)
    #   Us4 = (E_K*t)/d + (ps*qs - p_K*u_K)/d,  U_K4 = E_K
    #   NOTE: E_K is the TOTAL conserved energy (kinetic + internal),
    #   which was stored in U_K[4] at 112(%rsp).  (Cell offset 48 in the
    #   7-double state is only re_K, the internal part - using it here
    #   had corrupted the HLLC energy flux.)
    vmovsd 112(%rsp,%rbx,1), %xmm2 # E_K = U_K[4]
    vmulsd %xmm11, %xmm2, %xmm3    # E_K*t
    vdivsd %xmm12, %xmm3, %xmm3    # /d
    vmulsd %xmm8, %xmm9, %xmm4     # ps*qs
    vmovsd 32(%rdx), %xmm5         # p_K
    vmulsd 8(%rdx), %xmm5, %xmm5   # p_K*u_K
    vsubsd %xmm5, %xmm4, %xmm4     # ps*qs - p_K*u_K
    vdivsd %xmm12, %xmm4, %xmm4    # /d
    vaddsd %xmm4, %xmm3, %xmm3     # Us4
    vsubsd %xmm2, %xmm3, %xmm3     # Us4 - U_K4
    vmulsd %xmm13, %xmm3, %xmm3
    vaddsd 32(%rsp,%rbx,1), %xmm3, %xmm3
    vmovsd %xmm3, 32(%r9)
    jmp    .Ladv

    # ==================================================================
    # next face
    # ==================================================================
.Ladv:
    addq  $56, %r10
    addq  $56, %r11
    addq  $8, %rcx
    addq  $40, %r9
    decq  %rdi
    jnz   .Lface_loop
    addq  $176, %rsp
    popq  %rbx
    ret

    # ==================================================================
    # HLLE
    #   F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    # ==================================================================
.Lhlle:
    vpxor  %xmm0, %xmm0, %xmm0
    vcomisd %xmm14, %xmm0          # 0 vs SL
    jb     .Lcopy_FL               # SL > 0 -> F = F_L
    vcomisd %xmm15, %xmm0          # 0 vs SR
    ja     .Lcopy_FR               # SR < 0 -> F = F_R
    vmulsd %xmm14, %xmm15, %xmm10  # SR*SL
    vsubsd %xmm14, %xmm15, %xmm11  # SR - SL
    # component 0
    vmulsd 0(%rsp), %xmm15, %xmm0  # SR*F_L
    vmulsd 40(%rsp), %xmm14, %xmm1 # SL*F_R
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 120(%rsp), %xmm2
    vsubsd 80(%rsp), %xmm2, %xmm2  # U_R - U_L
    vmulsd %xmm10, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm11, %xmm0, %xmm0
    vmovsd %xmm0, 0(%r9)
    # component 1
    vmulsd 8(%rsp), %xmm15, %xmm0
    vmulsd 48(%rsp), %xmm14, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 128(%rsp), %xmm2
    vsubsd 88(%rsp), %xmm2, %xmm2
    vmulsd %xmm10, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm11, %xmm0, %xmm0
    vmovsd %xmm0, 8(%r9)
    # component 2
    vmulsd 16(%rsp), %xmm15, %xmm0
    vmulsd 56(%rsp), %xmm14, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 136(%rsp), %xmm2
    vsubsd 96(%rsp), %xmm2, %xmm2
    vmulsd %xmm10, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm11, %xmm0, %xmm0
    vmovsd %xmm0, 16(%r9)
    # component 3
    vmulsd 24(%rsp), %xmm15, %xmm0
    vmulsd 64(%rsp), %xmm14, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 144(%rsp), %xmm2
    vsubsd 104(%rsp), %xmm2, %xmm2
    vmulsd %xmm10, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm11, %xmm0, %xmm0
    vmovsd %xmm0, 24(%r9)
    # component 4
    vmulsd 32(%rsp), %xmm15, %xmm0
    vmulsd 72(%rsp), %xmm14, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 152(%rsp), %xmm2
    vsubsd 112(%rsp), %xmm2, %xmm2
    vmulsd %xmm10, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm11, %xmm0, %xmm0
    vmovsd %xmm0, 32(%r9)
    jmp    .Ladv

    # ==================================================================
    # zero-flux face
    # ==================================================================
.Lzero_flux:
    vpxor  %xmm0, %xmm0, %xmm0
    vmovups %xmm0, 0(%r9)
    vmovups %xmm0, 16(%r9)
    vmovsd %xmm0, 32(%r9)
    jmp    .Ladv

    # ==================================================================
    # copy F_L / F_R to the output face
    # ==================================================================
.Lcopy_FL:
    vmovups 0(%rsp), %xmm0
    vmovups %xmm0, 0(%r9)
    vmovups 16(%rsp), %xmm0
    vmovups %xmm0, 16(%r9)
    vmovsd 32(%rsp), %xmm0
    vmovsd %xmm0, 32(%r9)
    jmp    .Ladv

.Lcopy_FR:
    vmovups 40(%rsp), %xmm0
    vmovups %xmm0, 0(%r9)
    vmovups 56(%rsp), %xmm0
    vmovups %xmm0, 16(%r9)
    vmovsd 72(%rsp), %xmm0
    vmovsd %xmm0, 32(%r9)
    jmp    .Ladv

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .p2align 3
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
