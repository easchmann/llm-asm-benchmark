# x86-64 assembly implementation of spark_riemann
# void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#                    long hybrid, double tiny, double *flux)
#
# Arguments (System V AMD64 ABI):
# rdi = n
# rsi = qm
# rdx = qp
# rcx = shock
# r8  = hybrid
# xmm0 = tiny
# r9  = flux

.globl spark_riemann
.type spark_riemann, @function
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $240, %rsp          # local variables space

    # Save arguments
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = qm
    mov %rdx, %r14          # r14 = qp
    mov %rcx, %r15          # r15 = shock
    mov %r8, %rbx           # rbx = hybrid
    movsd %xmm0, -8(%rbp)   # save tiny on stack

    # flux pointer already in r9
    xor %r10, %r10          # f = 0

.L_face_loop:
    cmp %r10, %r12
    jl .L_done               # while f <= n

    # L = qp + 7*f
    # R = qm + 7*(f+1)
    mov %r10, %rax
    imul $7, %rax
    imul $8, %rax           # offset in bytes

    lea (%r14, %rax), %r11  # r11 = L (qp + 7*f*8)
    mov %r10, %rcx
    inc %rcx
    imul $7, %rcx
    imul $8, %rcx
    lea (%r13, %rcx), %r8   # r8 = R (qm + 7*(f+1)*8)

    # F = flux + 5*f
    mov %r10, %rax
    imul $5, %rax
    imul $8, %rax
    lea (%r9, %rax), %rax   # rax = F

    # Load values
    movsd (%r11), %xmm1     # xmm1 = rL (DENS)
    movsd 8(%r11), %xmm2    # xmm2 = uL (VELX)
    movsd 32(%r11), %xmm3   # xmm3 = pL (PRES)
    movsd (%r8), %xmm4      # xmm4 = rR (DENS)
    movsd 8(%r8), %xmm5     # xmm5 = uR (VELX)
    movsd 32(%r8), %xmm6    # xmm6 = pR (PRES)

    # Check tiny condition
    movsd -8(%rbp), %xmm7   # xmm7 = tiny
    movsd %xmm1, %xmm8
    movsd %xmm4, %xmm9
    movsd %xmm3, %xmm10
    movsd %xmm6, %xmm11

    # Check if (rL < tiny && rL > 0)
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm8
    jbe .L_check_rR
    comisd %xmm7, %xmm8
    jae .L_check_rR
    jmp .L_zero_flux

.L_check_rR:
    comisd %xmm0, %xmm9
    jbe .L_check_pL
    comisd %xmm7, %xmm9
    jae .L_check_pL
    jmp .L_zero_flux

.L_check_pL:
    comisd %xmm0, %xmm10
    jbe .L_check_pR
    comisd %xmm7, %xmm10
    jae .L_check_pR
    jmp .L_zero_flux

.L_check_pR:
    comisd %xmm0, %xmm11
    jbe .L_compute_c
    comisd %xmm7, %xmm11
    jae .L_compute_c

.L_zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .L_next_face

.L_compute_c:
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd 40(%r11), %xmm7   # xmm7 = L[GAMC]
    movsd %xmm3, %xmm8      # xmm8 = pL
    mulsd %xmm7, %xmm8      # xmm8 = GAMC * pL
    divsd %xmm1, %xmm8      # xmm8 = GAMC * pL / rL
    sqrtsd %xmm8, %xmm8     # xmm8 = cL

    # cR = sqrt(R[GAMC] * pR / rR)
    movsd 40(%r8), %xmm7    # xmm7 = R[GAMC]
    movsd %xmm6, %xmm9      # xmm9 = pR
    mulsd %xmm7, %xmm9      # xmm9 = GAMC * pR
    divsd %xmm4, %xmm9      # xmm9 = GAMC * pR / rR
    sqrtsd %xmm9, %xmm9     # xmm9 = cR

    # SL = min(uL - cL, uR - cR)
    movsd %xmm2, %xmm10     # xmm10 = uL
    subsd %xmm8, %xmm10     # xmm10 = uL - cL
    movsd %xmm5, %xmm11     # xmm11 = uR
    subsd %xmm9, %xmm11     # xmm11 = uR - cR
    comisd %xmm11, %xmm10
    jle .L_sl_set
    movsd %xmm11, %xmm10

.L_sl_set:
    movsd %xmm10, -16(%rbp) # save SL

    # SR = max(uL + cL, uR + cR)
    movsd %xmm2, %xmm10     # xmm10 = uL
    addsd %xmm8, %xmm10     # xmm10 = uL + cL
    movsd %xmm5, %xmm11     # xmm11 = uR
    addsd %xmm9, %xmm11     # xmm11 = uR + cR
    comisd %xmm10, %xmm11
    jge .L_sr_set
    movsd %xmm10, %xmm11

.L_sr_set:
    movsd %xmm11, -24(%rbp) # save SR

    # Compute u2L and u2R
    movsd 8(%r11), %xmm7    # VELX
    movsd 16(%r11), %xmm8   # VELY
    movsd 24(%r11), %xmm9   # VELZ
    mulsd %xmm7, %xmm7
    movsd %xmm7, %xmm10
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm10
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm10     # xmm10 = u2L
    movsd %xmm10, -32(%rbp) # save u2L

    movsd 8(%r8), %xmm7     # VELX
    movsd 16(%r8), %xmm8    # VELY
    movsd 24(%r8), %xmm9    # VELZ
    mulsd %xmm7, %xmm7
    movsd %xmm7, %xmm10
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm10
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm10     # xmm10 = u2R
    movsd %xmm10, -40(%rbp) # save u2R

    # Build UL, UR, FL, FR
    # UL[0] = rL
    movsd %xmm1, -48(%rbp)

    # UL[1] = rL * uL
    movsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, -56(%rbp)

    # UL[2] = rL * L[VELY]
    movsd %xmm1, %xmm7
    movsd 16(%r11), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm7, -64(%rbp)

    # UL[3] = rL * L[VELZ]
    movsd %xmm1, %xmm7
    movsd 24(%r11), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm7, -72(%rbp)

    # UL[4] = 0.5 * rL * u2L + L[RHOE]
    movsd -32(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd .Lhalf(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd 48(%r11), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -80(%rbp)

    # UR[0] = rR
    movsd %xmm4, -88(%rbp)

    # UR[1] = rR * uR
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm7, -96(%rbp)

    # UR[2] = rR * R[VELY]
    movsd %xmm4, %xmm7
    movsd 16(%r8), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm7, -104(%rbp)

    # UR[3] = rR * R[VELZ]
    movsd %xmm4, %xmm7
    movsd 24(%r8), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm7, -112(%rbp)

    # UR[4] = 0.5 * rR * u2R + R[RHOE]
    movsd -40(%rbp), %xmm7
    mulsd %xmm4, %xmm7
    movsd .Lhalf(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd 48(%r8), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -120(%rbp)

    # FL[0] = rL * uL
    movsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, -128(%rbp)

    # FL[1] = FL[0] * uL + pL
    movsd -128(%rbp), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    movsd %xmm7, -136(%rbp)

    # FL[2] = FL[0] * L[VELY]
    movsd -128(%rbp), %xmm7
    movsd 16(%r11), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp)

    # FL[3] = FL[0] * L[VELZ]
    movsd -128(%rbp), %xmm7
    movsd 24(%r11), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm7, -152(%rbp)

    # FL[4] = (UL[4] + pL) * uL
    movsd -80(%rbp), %xmm7
    addsd %xmm3, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, -160(%rbp)

    # FR[0] = rR * uR
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm7, -168(%rbp)

    # FR[1] = FR[0] * uR + pR
    movsd -168(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -176(%rbp)

    # FR[2] = FR[0] * R[VELY]
    movsd -168(%rbp), %xmm7
    movsd 16(%r8), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm7, -184(%rbp)

    # FR[3] = FR[0] * R[VELZ]
    movsd -168(%rbp), %xmm7
    movsd 24(%r8), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm7, -192(%rbp)

    # FR[4] = (UR[4] + pR) * uR
    movsd -120(%rbp), %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm7, -200(%rbp)

    # Check hybrid condition
    cmp $0, %rbx
    je .L_no_hybrid
    mov %r10, %rcx
    mov (%r15, %rcx, 8), %rdx       # shock[f]
    mov 8(%r15, %rcx, 8), %rsi      # shock[f+1]
    or %rsi, %rdx
    je .L_no_hybrid

    # Hybrid case
    movsd -16(%rbp), %xmm7          # SL
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm7
    jg .L_hybrid_sl_pos
    movsd -24(%rbp), %xmm7          # SR
    comisd %xmm0, %xmm7
    jl .L_hybrid_sr_neg
    jmp .L_hybrid_middle

.L_hybrid_sl_pos:
    # Output FL
    movsd -128(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .L_next_face

.L_hybrid_sr_neg:
    # Output FR
    movsd -168(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .L_next_face

.L_hybrid_middle:
    # F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    movsd -16(%rbp), %xmm7          # SL
    movsd -24(%rbp), %xmm8          # SR
    subsd %xmm7, %xmm8              # SR - SL
    
    # v = 0
    movsd -128(%rbp), %xmm0         # FL[0]
    mulsd -24(%rbp), %xmm0
    movsd -168(%rbp), %xmm1         # FR[0]
    mulsd -16(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1
    mulsd -16(%rbp), %xmm1
    movsd -88(%rbp), %xmm2          # UR[0]
    subsd -48(%rbp), %xmm2          # UR[0] - UL[0]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, (%rax)
    
    # v = 1
    movsd -136(%rbp), %xmm0         # FL[1]
    mulsd -24(%rbp), %xmm0
    movsd -176(%rbp), %xmm1         # FR[1]
    mulsd -16(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1
    mulsd -16(%rbp), %xmm1
    movsd -96(%rbp), %xmm2          # UR[1]
    subsd -56(%rbp), %xmm2          # UR[1] - UL[1]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 8(%rax)
    
    # v = 2
    movsd -144(%rbp), %xmm0         # FL[2]
    mulsd -24(%rbp), %xmm0
    movsd -184(%rbp), %xmm1         # FR[2]
    mulsd -16(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1
    mulsd -16(%rbp), %xmm1
    movsd -104(%rbp), %xmm2         # UR[2]
    subsd -64(%rbp), %xmm2          # UR[2] - UL[2]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 16(%rax)
    
    # v = 3
    movsd -152(%rbp), %xmm0         # FL[3]
    mulsd -24(%rbp), %xmm0
    movsd -192(%rbp), %xmm1         # FR[3]
    mulsd -16(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1
    mulsd -16(%rbp), %xmm1
    movsd -112(%rbp), %xmm2         # UR[3]
    subsd -72(%rbp), %xmm2          # UR[3] - UL[3]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 24(%rax)
    
    # v = 4
    movsd -160(%rbp), %xmm0         # FL[4]
    mulsd -24(%rbp), %xmm0
    movsd -200(%rbp), %xmm1         # FR[4]
    mulsd -16(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1
    mulsd -16(%rbp), %xmm1
    movsd -120(%rbp), %xmm2         # UR[4]
    subsd -80(%rbp), %xmm2          # UR[4] - UL[4]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 32(%rax)
    
    jmp .L_next_face

.L_no_hybrid:
    # Check if SL >= 0
    movsd -16(%rbp), %xmm7          # SL
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm7
    jge .L_output_fl

    # Compute qs
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))

    movsd -24(%rbp), %xmm10         # SR
    movsd -16(%rbp), %xmm11         # SL
    
    movsd %xmm4, %xmm7              # rR
    movsd %xmm5, %xmm8              # uR
    movsd %xmm10, %xmm9             # SR
    subsd %xmm8, %xmm9              # SR - uR
    movsd %xmm9, -208(%rbp)          # save nR

    movsd %xmm1, %xmm7              # rL
    movsd %xmm2, %xmm8              # uL
    movsd %xmm11, %xmm9             # SL
    subsd %xmm8, %xmm9              # SL - uL
    movsd %xmm9, -216(%rbp)          # save nL

    # numerator = rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    mulsd -208(%rbp), %xmm7

    movsd %xmm1, %xmm8
    mulsd %xmm2, %xmm8
    mulsd -216(%rbp), %xmm8
    subsd %xmm8, %xmm7

    addsd %xmm3, %xmm7
    subsd %xmm6, %xmm7              # numerator in xmm7

    # denominator = rR*(SR-uR) - rL*(SL-uL)
    movsd %xmm4, %xmm8
    mulsd -208(%rbp), %xmm8

    movsd %xmm1, %xmm9
    mulsd -216(%rbp), %xmm9
    subsd %xmm9, %xmm8              # denominator in xmm8

    divsd %xmm8, %xmm7
    movsd %xmm7, -224(%rbp)          # save qs

    # dL = SL - qs
    movsd %xmm11, %xmm7
    subsd -224(%rbp), %xmm7
    movsd %xmm7, -232(%rbp)          # save dL

    # dR = SR - qs
    movsd %xmm10, %xmm7
    subsd -224(%rbp), %xmm7
    movsd %xmm7, -240(%rbp)          # save dR

    # ps = rL * nL * (qs - uL) + pL
    movsd %xmm1, %xmm7
    mulsd -216(%rbp), %xmm7
    movsd -224(%rbp), %xmm8
    subsd %xmm2, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm3, %xmm7
    movsd %xmm7, -248(%rbp)          # save ps

    # Check if qs >= 0
    movsd -224(%rbp), %xmm7
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm7
    jge .L_qs_positive

    # Check if SR >= 0
    movsd -24(%rbp), %xmm7
    comisd %xmm0, %xmm7
    jge .L_qs_negative_sr_positive

    # else output FR
    movsd -168(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .L_next_face

.L_qs_positive:
    # S = SL, U = UL, FF = FL
    # US[0] = UL[0] * nL / dL
    movsd -48(%rbp), %xmm7          # UL[0]
    mulsd -216(%rbp), %xmm7         # nL
    divsd -232(%rbp), %xmm7         # dL
    movsd %xmm7, -256(%rbp)          # US[0]

    # US[1] = US[0] * qs
    movsd -224(%rbp), %xmm8         # qs
    mulsd %xmm7, %xmm8
    movsd %xmm8, -264(%rbp)          # US[1]

    # US[2] = UL[2] * nL / dL
    movsd -64(%rbp), %xmm7          # UL[2]
    mulsd -216(%rbp), %xmm7         # nL
    divsd -232(%rbp), %xmm7         # dL
    movsd %xmm7, -272(%rbp)          # US[2]

    # US[3] = UL[3] * nL / dL
    movsd -72(%rbp), %xmm7          # UL[3]
    mulsd -216(%rbp), %xmm7         # nL
    divsd -232(%rbp), %xmm7         # dL
    movsd %xmm7, -280(%rbp)          # US[3]

    # US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL
    movsd -80(%rbp), %xmm7          # UL[4]
    mulsd -216(%rbp), %xmm7         # nL
    divsd -232(%rbp), %xmm7         # dL

    movsd -248(%rbp), %xmm8         # ps
    mulsd -224(%rbp), %xmm8         # qs
    movsd %xmm3, %xmm9              # pL
    mulsd %xmm2, %xmm9              # uL
    subsd %xmm9, %xmm8
    divsd -232(%rbp), %xmm8         # dL
    addsd %xmm8, %xmm7
    movsd %xmm7, -288(%rbp)          # US[4]

    jmp .L_compute_hybrid_flux

.L_qs_negative_sr_positive:
    # S = SR, U = UR, FF = FR
    # US[0] = UR[0] * nR / dR
    movsd -88(%rbp), %xmm7          # UR[0]
    mulsd -208(%rbp), %xmm7         # nR
    divsd -240(%rbp), %xmm7         # dR
    movsd %xmm7, -256(%rbp)          # US[0]

    # US[1] = US[0] * qs
    movsd -224(%rbp), %xmm8         # qs
    mulsd %xmm7, %xmm8
    movsd %xmm8, -264(%rbp)          # US[1]

    # US[2] = UR[2] * nR / dR
    movsd -104(%rbp), %xmm7         # UR[2]
    mulsd -208(%rbp), %xmm7         # nR
    divsd -240(%rbp), %xmm7         # dR
    movsd %xmm7, -272(%rbp)          # US[2]

    # US[3] = UR[3] * nR / dR
    movsd -112(%rbp), %xmm7         # UR[3]
    mulsd -208(%rbp), %xmm7         # nR
    divsd -240(%rbp), %xmm7         # dR
    movsd %xmm7, -280(%rbp)          # US[3]

    # US[4] = UR[4] * nR / dR + (ps * qs - pR * uR) / dR
    movsd -120(%rbp), %xmm7         # UR[4]
    mulsd -208(%rbp), %xmm7         # nR
    divsd -240(%rbp), %xmm7         # dR

    movsd -248(%rbp), %xmm8         # ps
    mulsd -224(%rbp), %xmm8         # qs
    movsd %xmm6, %xmm9              # pR
    mulsd %xmm5, %xmm9              # uR
    subsd %xmm9, %xmm8
    divsd -240(%rbp), %xmm8         # dR
    addsd %xmm8, %xmm7
    movsd %xmm7, -288(%rbp)          # US[4]

    jmp .L_compute_hybrid_flux_sr

.L_compute_hybrid_flux:
    # Use SL, FL
    movsd -16(%rbp), %xmm7          # SL
    
    # F[0] = FL[0] + S * (US[0] - UL[0])
    movsd -256(%rbp), %xmm0         # US[0]
    subsd -48(%rbp), %xmm0          # UL[0]
    mulsd %xmm7, %xmm0
    addsd -128(%rbp), %xmm0         # FL[0]
    movsd %xmm0, (%rax)

    # F[1] = FL[1] + S * (US[1] - UL[1])
    movsd -264(%rbp), %xmm0         # US[1]
    subsd -56(%rbp), %xmm0          # UL[1]
    mulsd %xmm7, %xmm0
    addsd -136(%rbp), %xmm0         # FL[1]
    movsd %xmm0, 8(%rax)

    # F[2] = FL[2] + S * (US[2] - UL[2])
    movsd -272(%rbp), %xmm0         # US[2]
    subsd -64(%rbp), %xmm0          # UL[2]
    mulsd %xmm7, %xmm0
    addsd -144(%rbp), %xmm0         # FL[2]
    movsd %xmm0, 16(%rax)

    # F[3] = FL[3] + S * (US[3] - UL[3])
    movsd -280(%rbp), %xmm0         # US[3]
    subsd -72(%rbp), %xmm0          # UL[3]
    mulsd %xmm7, %xmm0
    addsd -152(%rbp), %xmm0         # FL[3]
    movsd %xmm0, 24(%rax)

    # F[4] = FL[4] + S * (US[4] - UL[4])
    movsd -288(%rbp), %xmm0         # US[4]
    subsd -80(%rbp), %xmm0          # UL[4]
    mulsd %xmm7, %xmm0
    addsd -160(%rbp), %xmm0         # FL[4]
    movsd %xmm0, 32(%rax)

    jmp .L_next_face

.L_compute_hybrid_flux_sr:
    # Use SR, FR
    movsd -24(%rbp), %xmm7          # SR

    # F[0] = FR[0] + S * (US[0] - UR[0])
    movsd -256(%rbp), %xmm0         # US[0]
    subsd -88(%rbp), %xmm0          # UR[0]
    mulsd %xmm7, %xmm0
    addsd -168(%rbp), %xmm0         # FR[0]
    movsd %xmm0, (%rax)

    # F[1] = FR[1] + S * (US[1] - UR[1])
    movsd -264(%rbp), %xmm0         # US[1]
    subsd -96(%rbp), %xmm0          # UR[1]
    mulsd %xmm7, %xmm0
    addsd -176(%rbp), %xmm0         # FR[1]
    movsd %xmm0, 8(%rax)

    # F[2] = FR[2] + S * (US[2] - UR[2])
    movsd -272(%rbp), %xmm0         # US[2]
    subsd -104(%rbp), %xmm0         # UR[2]
    mulsd %xmm7, %xmm0
    addsd -184(%rbp), %xmm0         # FR[2]
    movsd %xmm0, 16(%rax)

    # F[3] = FR[3] + S * (US[3] - UR[3])
    movsd -280(%rbp), %xmm0         # US[3]
    subsd -112(%rbp), %xmm0         # UR[3]
    mulsd %xmm7, %xmm0
    addsd -192(%rbp), %xmm0         # FR[3]
    movsd %xmm0, 24(%rax)

    # F[4] = FR[4] + S * (US[4] - UR[4])
    movsd -288(%rbp), %xmm0         # US[4]
    subsd -120(%rbp), %xmm0         # UR[4]
    mulsd %xmm7, %xmm0
    addsd -200(%rbp), %xmm0         # FR[4]
    movsd %xmm0, 32(%rax)

    jmp .L_next_face

.L_output_fl:
    # Output FL
    movsd -128(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 32(%rax)

.L_next_face:
    inc %r10
    jmp .L_face_loop

.L_done:
    add $240, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5
