.globl spark_riemann
.align 16

# void spark_riemann(long n, const double *qm, const double *qp, 
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $240, %rsp           # local variables on stack

    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = qm
    mov %rdx, %r14           # r14 = qp
    mov %rcx, %r15           # r15 = shock
    mov %r8, %rbx            # rbx = hybrid
    movsd %xmm0, -8(%rbp)    # [rbp-8] = tiny
    mov %r9, %r10            # r10 = flux

    xor %r11, %r11           # r11 = f (loop counter)

.Lface_loop:
    cmp %r11, %r12           # f <= n?
    jl .Lface_loop_end

    # Load L = qp + 7*(f)
    # Load R = qm + 7*(f+1)
    mov %r11, %rax
    imul $56, %rax           # 7*8 = 56
    mov %rax, %r8            # r8 = 7*f*8

    lea (%r14,%r8,1), %rsi   # rsi = L = qp + 7*f*8
    lea 56(%r13,%r8,1), %rdx # rdx = R = qm + 7*(f+1)*8

    # Extract: rL = L[0], uL = L[1], pL = L[4]
    movsd (%rsi), %xmm1      # xmm1 = rL
    movsd 8(%rsi), %xmm2     # xmm2 = uL
    movsd 32(%rsi), %xmm3    # xmm3 = pL
    
    # Extract: rR = R[0], uR = R[1], pR = R[4]
    movsd (%rdx), %xmm4      # xmm4 = rR
    movsd 8(%rdx), %xmm5     # xmm5 = uR
    movsd 32(%rdx), %xmm6    # xmm6 = pR

    movsd %xmm1, -16(%rbp)   # [rbp-16] = rL
    movsd %xmm2, -24(%rbp)   # [rbp-24] = uL
    movsd %xmm3, -32(%rbp)   # [rbp-32] = pL
    movsd %xmm4, -40(%rbp)   # [rbp-40] = rR
    movsd %xmm5, -48(%rbp)   # [rbp-48] = uR
    movsd %xmm6, -56(%rbp)   # [rbp-56] = pR

    movsd -8(%rbp), %xmm0    # xmm0 = tiny
    
    # Check tiny condition
    xor %eax, %eax           # tiny_flag = 0
    
    # (rL < tiny && rL > 0)?
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm1
    jbe .Ltiny_check_rL_end
    comisd %xmm1, %xmm0
    ja .Ltiny_flag_set
.Ltiny_check_rL_end:
    
    # (rR < tiny && rR > 0)?
    comisd %xmm7, %xmm4
    jbe .Ltiny_check_rR_end
    comisd %xmm4, %xmm0
    ja .Ltiny_flag_set
.Ltiny_check_rR_end:
    
    # (pL < tiny && pL > 0)?
    comisd %xmm7, %xmm3
    jbe .Ltiny_check_pL_end
    comisd %xmm3, %xmm0
    ja .Ltiny_flag_set
.Ltiny_check_pL_end:
    
    # (pR < tiny && pR > 0)?
    comisd %xmm7, %xmm6
    jbe .Ltiny_check_pR_end
    comisd %xmm6, %xmm0
    ja .Ltiny_flag_set
.Ltiny_check_pR_end:
    
    jmp .Ltiny_check_done
.Ltiny_flag_set:
    mov $1, %eax             # tiny_flag = 1
.Ltiny_check_done:
    
    # If tiny_flag, set flux to zero
    cmp $1, %eax
    jne .Ltiny_not_set
    
    mov %r11, %rax
    imul $40, %rax           # 5*8 = 40
    lea (%r10,%rax,1), %rsi  # rsi = flux + 5*f*8
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rsi)
    movsd %xmm0, 8(%rsi)
    movsd %xmm0, 16(%rsi)
    movsd %xmm0, 24(%rsi)
    movsd %xmm0, 32(%rsi)
    
    inc %r11
    jmp .Lface_loop

.Ltiny_not_set:
    # Calculate cL = sqrt(L[GAMC] * pL / rL)
    movsd 40(%r14,%r8,1), %xmm0  # xmm0 = L[GAMC]
    mulsd %xmm3, %xmm0          # xmm0 = L[GAMC] * pL
    divsd %xmm1, %xmm0          # xmm0 = L[GAMC] * pL / rL
    sqrtsd %xmm0, %xmm0         # xmm0 = cL
    movsd %xmm0, -64(%rbp)      # [rbp-64] = cL

    # Calculate cR = sqrt(R[GAMC] * pR / rR)
    movsd 40(56+%r14,%r8,1), %xmm0  # xmm0 = R[GAMC]
    mulsd %xmm6, %xmm0              # xmm0 = R[GAMC] * pR
    divsd %xmm4, %xmm0              # xmm0 = R[GAMC] * pR / rR
    sqrtsd %xmm0, %xmm0             # xmm0 = cR
    movsd %xmm0, -72(%rbp)          # [rbp-72] = cR

    # Calculate SL = min(uL - cL, uR - cR)
    movsd -64(%rbp), %xmm0         # xmm0 = cL
    movsd %xmm2, %xmm7             # xmm7 = uL
    subsd %xmm0, %xmm7             # xmm7 = uL - cL
    
    movsd -72(%rbp), %xmm0         # xmm0 = cR
    movsd %xmm5, %xmm8             # xmm8 = uR
    subsd %xmm0, %xmm8             # xmm8 = uR - cR
    
    comisd %xmm8, %xmm7
    jb .LSL_is_uL_cL
    movsd %xmm8, %xmm7
.LSL_is_uL_cL:
    movsd %xmm7, -80(%rbp)          # [rbp-80] = SL

    # Calculate SR = max(uL + cL, uR + cR)
    movsd -64(%rbp), %xmm0         # xmm0 = cL
    movsd %xmm2, %xmm7             # xmm7 = uL
    addsd %xmm0, %xmm7             # xmm7 = uL + cL
    
    movsd -72(%rbp), %xmm0         # xmm0 = cR
    movsd %xmm5, %xmm8             # xmm8 = uR
    addsd %xmm0, %xmm8             # xmm8 = uR + cR
    
    comisd %xmm8, %xmm7
    ja .LSR_is_uL_cL
    movsd %xmm8, %xmm7
.LSR_is_uL_cL:
    movsd %xmm7, -88(%rbp)          # [rbp-88] = SR

    # Calculate u2L and u2R
    movsd 8(%r14,%r8,1), %xmm0     # L[VELX]
    movsd %xmm0, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd 16(%r14,%r8,1), %xmm0    # L[VELY]
    movsd %xmm0, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    
    movsd 24(%r14,%r8,1), %xmm0    # L[VELZ]
    movsd %xmm0, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -96(%rbp)         # [rbp-96] = u2L

    movsd 8(56+%r14,%r8,1), %xmm0  # R[VELX]
    movsd %xmm0, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd 16(56+%r14,%r8,1), %xmm0 # R[VELY]
    movsd %xmm0, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    
    movsd 24(56+%r14,%r8,1), %xmm0 # R[VELZ]
    movsd %xmm0, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -104(%rbp)        # [rbp-104] = u2R

    # Build UL[0..4]
    movsd -16(%rbp), %xmm0         # rL
    movsd %xmm0, -112(%rbp)        # UL[0] = rL
    
    movsd -16(%rbp), %xmm0         # rL
    mulsd -24(%rbp), %xmm0         # rL * uL
    movsd %xmm0, -120(%rbp)        # UL[1] = rL * uL
    
    movsd -16(%rbp), %xmm0         # rL
    mulsd 16(%r14,%r8,1), %xmm0    # rL * L[VELY]
    movsd %xmm0, -128(%rbp)        # UL[2] = rL * L[VELY]
    
    movsd -16(%rbp), %xmm0         # rL
    mulsd 24(%r14,%r8,1), %xmm0    # rL * L[VELZ]
    movsd %xmm0, -136(%rbp)        # UL[3] = rL * L[VELZ]
    
    movsd -96(%rbp), %xmm0         # u2L
    mulsd -16(%rbp), %xmm0         # rL * u2L
    mulsd .Lhalf(%rip), %xmm0      # 0.5 * rL * u2L
    addsd 48(%r14,%r8,1), %xmm0    # + L[RHOE]
    movsd %xmm0, -144(%rbp)        # UL[4]

    # Build UR[0..4]
    movsd -40(%rbp), %xmm0         # rR
    movsd %xmm0, -152(%rbp)        # UR[0] = rR
    
    movsd -40(%rbp), %xmm0         # rR
    mulsd -48(%rbp), %xmm0         # rR * uR
    movsd %xmm0, -160(%rbp)        # UR[1] = rR * uR
    
    movsd -40(%rbp), %xmm0         # rR
    mulsd 16(56+%r14,%r8,1), %xmm0 # rR * R[VELY]
    movsd %xmm0, -168(%rbp)        # UR[2] = rR * R[VELY]
    
    movsd -40(%rbp), %xmm0         # rR
    mulsd 24(56+%r14,%r8,1), %xmm0 # rR * R[VELZ]
    movsd %xmm0, -176(%rbp)        # UR[3] = rR * R[VELZ]
    
    movsd -104(%rbp), %xmm0        # u2R
    mulsd -40(%rbp), %xmm0         # rR * u2R
    mulsd .Lhalf(%rip), %xmm0      # 0.5 * rR * u2R
    addsd 48(56+%r14,%r8,1), %xmm0 # + R[RHOE]
    movsd %xmm0, -184(%rbp)        # UR[4]

    # Build FL[0..4]
    movsd -16(%rbp), %xmm0         # rL
    mulsd -24(%rbp), %xmm0         # rL * uL
    movsd %xmm0, -192(%rbp)        # FL[0] = rL * uL
    
    movsd -192(%rbp), %xmm0        # FL[0]
    mulsd -24(%rbp), %xmm0         # FL[0] * uL
    addsd -32(%rbp), %xmm0         # + pL
    movsd %xmm0, -200(%rbp)        # FL[1] = FL[0] * uL + pL
    
    movsd -192(%rbp), %xmm0        # FL[0]
    mulsd 16(%r14,%r8,1), %xmm0    # FL[0] * L[VELY]
    movsd %xmm0, -208(%rbp)        # FL[2] = FL[0] * L[VELY]
    
    movsd -192(%rbp), %xmm0        # FL[0]
    mulsd 24(%r14,%r8,1), %xmm0    # FL[0] * L[VELZ]
    movsd %xmm0, -216(%rbp)        # FL[3] = FL[0] * L[VELZ]
    
    movsd -144(%rbp), %xmm0        # UL[4]
    addsd -32(%rbp), %xmm0         # UL[4] + pL
    mulsd -24(%rbp), %xmm0         # (UL[4] + pL) * uL
    movsd %xmm0, -224(%rbp)        # FL[4] = (UL[4] + pL) * uL

    # Build FR[0..4]
    movsd -40(%rbp), %xmm0         # rR
    mulsd -48(%rbp), %xmm0         # rR * uR
    movsd %xmm0, -232(%rbp)        # FR[0] = rR * uR
    
    movsd -232(%rbp), %xmm0        # FR[0]
    mulsd -48(%rbp), %xmm0         # FR[0] * uR
    addsd -56(%rbp), %xmm0         # + pR
    
    # Need more stack space...
    sub $80, %rsp
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rdx, -24(%rbp)
    movsd %xmm0, -240(%rbp)        # FR[1] = FR[0] * uR + pR
    
    movsd -232(%rbp), %xmm0        # FR[0]
    mulsd 16(56+%r14,%r8,1), %xmm0 # FR[0] * R[VELY]
    movsd %xmm0, -248(%rbp)        # FR[2] = FR[0] * R[VELY]
    
    movsd -232(%rbp), %xmm0        # FR[0]
    mulsd 24(56+%r14,%r8,1), %xmm0 # FR[0] * R[VELZ]
    movsd %xmm0, -256(%rbp)        # FR[3] = FR[0] * R[VELZ]
    
    movsd -184(%rbp), %xmm0        # UR[4]
    addsd -56(%rbp), %xmm0         # UR[4] + pR
    mulsd -48(%rbp), %xmm0         # (UR[4] + pR) * uR
    movsd %xmm0, -264(%rbp)        # FR[4] = (UR[4] + pR) * uR

    # Check hybrid condition
    cmp $0, %rbx
    je .Lnot_hybrid
    
    # Check shock[f] || shock[f+1]
    mov %r11, %rax
    mov (%r15,%rax,8), %ecx        # shock[f]
    mov 8(%r15,%rax,8), %edx       # shock[f+1]
    or %edx, %ecx
    je .Lnot_hybrid

    # hybrid && (shock[f] || shock[f+1])
    movsd -80(%rbp), %xmm0         # SL
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1            # SL > 0.0?
    jb .Lhybrid_use_FL
    
    movsd -88(%rbp), %xmm0         # SR
    comisd %xmm1, %xmm0            # SR < 0.0?
    ja .Lhybrid_use_hybrid

.Lhybrid_use_FL:
    # F = FL
    mov %r11, %rax
    imul $40, %rax
    lea (%r10,%rax,1), %rsi        # rsi = flux + 5*f*8
    
    movsd -192(%rbp), %xmm0
    movsd %xmm0, (%rsi)            # F[0] = FL[0]
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 8(%rsi)           # F[1] = FL[1]
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 16(%rsi)          # F[2] = FL[2]
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 24(%rsi)          # F[3] = FL[3]
    movsd -224(%rbp), %xmm0
    movsd %xmm0, 32(%rsi)          # F[4] = FL[4]
    
    inc %r11
    jmp .Lface_loop

.Lhybrid_use_hybrid:
    # Use HLL scheme
    movsd -88(%rbp), %xmm0         # SR
    movsd -80(%rbp), %xmm1         # SL
    subsd %xmm1, %xmm0             # SR - SL
    
    mov %r11, %rax
    imul $40, %rax
    lea (%r10,%rax,1), %rsi        # rsi = flux + 5*f*8
    
    # v = 0..4
    xor %ecx, %ecx
.Lhybrid_loop:
    cmp $5, %ecx
    je .Lhybrid_loop_end
    
    movsd -88(%rbp), %xmm1         # SR
    lea -192(%rbp), %rax
    movsd (%rax,%rcx,8), %xmm2     # FL[v]
    mulsd %xmm2, %xmm1
    
    movsd -80(%rbp), %xmm2         # SL
    lea -232(%rbp), %rax
    movsd (%rax,%rcx,8), %xmm3     # FR[v]
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1             # SR*FL[v] - SL*FR[v]
    
    movsd -88(%rbp), %xmm2         # SR
    movsd -80(%rbp), %xmm3         # SL
    mulsd %xmm3, %xmm2             # SR * SL
    
    lea -152(%rbp), %rax
    movsd (%rax,%rcx,8), %xmm3     # UR[v]
    lea -112(%rbp), %r9
    movsd (%r9,%rcx,8), %xmm4      # UL[v]
    subsd %xmm4, %xmm3             # UR[v] - UL[v]
    mulsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm1             # SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])
    movsd -88(%rbp), %xmm2
    movsd -80(%rbp), %xmm3
    subsd %xmm3, %xmm2             # SR - SL
    divsd %xmm2, %xmm1             # / (SR - SL)
    
    movsd %xmm1, (%rsi,%rcx,8)
    inc %ecx
    jmp .Lhybrid_loop

.Lhybrid_loop_end:
    inc %r11
    jmp .Lface_loop

.Lnot_hybrid:
    # Check SL >= 0.0
    movsd -80(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .Lnot_SL_ge_0
    
    # SL >= 0.0: F = FL
    mov %r11, %rax
    imul $40, %rax
    lea (%r10,%rax,1), %rsi
    
    movsd -192(%rbp), %xmm0
    movsd %xmm0, (%rsi)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 24(%rsi)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, 32(%rsi)
    
    inc %r11
    jmp .Lface_loop

.Lnot_SL_ge_0:
    # Calculate qs
    movsd -40(%rbp), %xmm0         # rR
    movsd -48(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    subsd %xmm1, %xmm2             # SR - uR
    mulsd %xmm2, %xmm0             # rR * (SR - uR)
    
    movsd -16(%rbp), %xmm1         # rL
    movsd -24(%rbp), %xmm2
    movsd -80(%rbp), %xmm3
    subsd %xmm2, %xmm3             # SL - uL
    mulsd %xmm3, %xmm1             # rL * (SL - uL)
    
    subsd %xmm1, %xmm0             # rR*(SR-uR) - rL*(SL-uL)
    
    movsd -32(%rbp), %xmm1         # pL
    movsd -56(%rbp), %xmm2         # pR
    subsd %xmm2, %xmm1             # pL - pR
    
    addsd %xmm1, %xmm0             # numerator
    
    movsd -40(%rbp), %xmm1         # rR
    movsd -48(%rbp), %xmm2
    movsd -88(%rbp), %xmm3
    subsd %xmm2, %xmm3             # SR - uR
    mulsd %xmm3, %xmm1             # rR * (SR - uR)
    
    movsd -16(%rbp), %xmm2         # rL
    movsd -24(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    subsd %xmm3, %xmm4             # SL - uL
    mulsd %xmm4, %xmm2             # rL * (SL - uL)
    
    subsd %xmm2, %xmm1             # denominator
    divsd %xmm1, %xmm0             # qs
    movsd %xmm0, -272(%rbp)        # [rbp-272] = qs

    # Calculate ps
    movsd -16(%rbp), %xmm0         # rL
    movsd -80(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1             # SL - uL
    mulsd %xmm1, %xmm0             # rL * nL
    
    movsd -272(%rbp), %xmm1        # qs
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1             # qs - uL
    mulsd %xmm1, %xmm0             # rL * nL * (qs - uL)
    
    addsd -32(%rbp), %xmm0         # + pL
    movsd %xmm0, -280(%rbp)        # [rbp-280] = ps

    # Check qs >= 0.0
    movsd -272(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .Lqs_negative

    # qs >= 0.0
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)        # [rbp-288] = S = SL
    
    # US[0] = UL[0] * nL / dL
    movsd -112(%rbp), %xmm0        # UL[0]
    movsd -80(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1             # nL = SL - uL
    mulsd %xmm1, %xmm0             # UL[0] * nL
    
    movsd -80(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    subsd %xmm2, %xmm1             # dL = SL - qs
    divsd %xmm1, %xmm0             # UL[0] * nL / dL
    movsd %xmm0, -296(%rbp)        # US[0]
    
    # US[1] = US[0] * qs
    movsd -296(%rbp), %xmm0
    mulsd -272(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)        # US[1]
    
    # US[2] = UL[2] * nL / dL
    movsd -128(%rbp), %xmm0        # UL[2]
    movsd -80(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1             # nL = SL - uL
    mulsd %xmm1, %xmm0
    
    movsd -80(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    subsd %xmm2, %xmm1             # dL = SL - qs
    divsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)        # US[2]
    
    # US[3] = UL[3] * nL / dL
    movsd -136(%rbp), %xmm0        # UL[3]
    movsd -80(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1             # nL = SL - uL
    mulsd %xmm1, %xmm0
    
    movsd -80(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    subsd %xmm2, %xmm1             # dL = SL - qs
    divsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp)        # US[3]
    
    # US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL
    movsd -144(%rbp), %xmm0        # UL[4]
    movsd -80(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1             # nL = SL - uL
    mulsd %xmm1, %xmm0
    
    movsd -80(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    subsd %xmm2, %xmm1             # dL = SL - qs
    divsd %xmm1, %xmm0             # UL[4] * nL / dL
    
    movsd -280(%rbp), %xmm1        # ps
    movsd -272(%rbp), %xmm2        # qs
    mulsd %xmm2, %xmm1             # ps * qs
    
    movsd -32(%rbp), %xmm2         # pL
    movsd -24(%rbp), %xmm3         # uL
    mulsd %xmm3, %xmm2             # pL * uL
    
    subsd %xmm2, %xmm1             # ps * qs - pL * uL
    
    movsd -80(%rbp), %xmm2
    movsd -272(%rbp), %xmm3
    subsd %xmm3, %xmm2             # dL
    divsd %xmm2, %xmm1             # (ps*qs - pL*uL) / dL
    
    addsd %xmm1, %xmm0             # UL[4]*nL/dL + (ps*qs-pL*uL)/dL
    movsd %xmm0, -328(%rbp)        # US[4]
    
    jmp .Lcompute_flux

.Lqs_negative:
    # Check SR >= 0.0
    movsd -88(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .Lsr_negative
    
    # SR >= 0.0
    movsd -88(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)        # [rbp-288] = S = SR
    
    # US[0] = UR[0] * nR / dR
    movsd -152(%rbp), %xmm0        # UR[0]
    movsd -88(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    subsd %xmm2, %xmm1             # nR = SR - uR
    mulsd %xmm1, %xmm0
    
    movsd -88(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    subsd %xmm2, %xmm1             # dR = SR - qs
    divsd %xmm1, %xmm0
    movsd %xmm0, -296(%rbp)        # US[0]
    
    # US[1] = US[0] * qs
    movsd -296(%rbp), %xmm0
    mulsd -272(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)        # US[1]
    
    # US[2] = UR[2] * nR / dR
    movsd -168(%rbp), %xmm0        # UR[2]
    movsd -88(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    subsd %xmm2, %xmm1             # nR = SR - uR
    mulsd %xmm1, %xmm0
    
    movsd -88(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    subsd %xmm2, %xmm1             # dR = SR - qs
    divsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)        # US[2]
    
    # US[3] = UR[3] * nR / dR
    movsd -176(%rbp), %xmm0        # UR[3]
    movsd -88(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    subsd %xmm2, %xmm1             # nR = SR - uR
    mulsd %xmm1, %xmm0
    
    movsd -88(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    subsd %xmm2, %xmm1             # dR = SR - qs
    divsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp)        # US[3]
    
    # US[4] = UR[4] * nR / dR + (ps * qs - pR * uR) / dR
    movsd -184(%rbp), %xmm0        # UR[4]
    movsd -88(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    subsd %xmm2, %xmm1             # nR = SR - uR
    mulsd %xmm1, %xmm0
    
    movsd -88(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    subsd %xmm2, %xmm1             # dR = SR - qs
    divsd %xmm1, %xmm0
    
    movsd -280(%rbp), %xmm1        # ps
    movsd -272(%rbp), %xmm2        # qs
    mulsd %xmm2, %xmm1             # ps * qs
    
    movsd -56(%rbp), %xmm2         # pR
    movsd -48(%rbp), %xmm3         # uR
    mulsd %xmm3, %xmm2             # pR * uR
    
    subsd %xmm2, %xmm1             # ps * qs - pR * uR
    
    movsd -88(%rbp), %xmm2
    movsd -272(%rbp), %xmm3
    subsd %xmm3, %xmm2             # dR
    divsd %xmm2, %xmm1             # (ps*qs - pR*uR) / dR
    
    addsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)        # US[4]
    
    jmp .Lcompute_flux

.Lsr_negative:
    # SR < 0.0: F = FR and continue
    mov %r11, %rax
    imul $40, %rax
    lea (%r10,%rax,1), %rsi
    
    movsd -232(%rbp), %xmm0
    movsd %xmm0, (%rsi)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 24(%rsi)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 32(%rsi)
    
    inc %r11
    jmp .Lface_loop

.Lcompute_flux:
    # F[v] = FF[v] + S * (US[v] - U[v])
    
    # Determine which branch to use
    movsd -272(%rbp), %xmm0        # qs
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .Luse_left_state
    
    # qs >= 0, use left
    lea -192(%rbp), %rsi           # FF = FL
    lea -112(%rbp), %rdx           # U = UL
    jmp .Ldo_final_flux

.Luse_left_state:
    # This shouldn't happen as we already checked qs in .Lqs_negative
    lea -192(%rbp), %rsi           # FF = FL
    lea -112(%rbp), %rdx           # U = UL

.Ldo_final_flux:
    mov %r11, %rax
    imul $40, %rax
    lea (%r10,%rax,1), %r9         # r9 = flux + 5*f*8
    
    xor %ecx, %ecx
.Lfinal_flux_loop:
    cmp $5, %ecx
    je .Lfinal_flux_loop_end
    
    lea -296(%rbp), %rax           # US
    movsd (%rax,%rcx,8), %xmm0     # US[v]
    movsd (%rdx,%rcx,8), %xmm1     # U[v]
    subsd %xmm1, %xmm0             # US[v] - U[v]
    
    movsd -288(%rbp), %xmm1        # S
    mulsd %xmm0, %xmm1             # S * (US[v] - U[v])
    
    movsd (%rsi,%rcx,8), %xmm0     # FF[v]
    addsd %xmm1, %xmm0             # FF[v] + S*(US[v]-U[v])
    
    movsd %xmm0, (%r9,%rcx,8)
    inc %ecx
    jmp .Lfinal_flux_loop

.Lfinal_flux_loop_end:
    inc %r11
    jmp .Lface_loop

.Lface_loop_end:
    add $240, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lhalf: .double 0.5
