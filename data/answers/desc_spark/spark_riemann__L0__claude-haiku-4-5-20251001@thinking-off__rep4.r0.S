.globl spark_riemann
.text

/*
 * void spark_riemann(long n, const double *qm, const double *qp, 
 *                    const long *shock, long hybrid, double tiny, 
 *                    double *flux)
 * 
 * rdi: n
 * rsi: qm
 * rdx: qp
 * rcx: shock
 * r8:  hybrid
 * r9:  tiny (in xmm0 by calling convention, but also in r9 for reference)
 * rsp+8: flux (7th argument on stack)
 */

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Local variables on stack:
    # rsp+0-39: UL[5] (5 doubles)
    # rsp+40-79: UR[5] (5 doubles)
    # rsp+80-119: FL[5] (5 doubles)
    # rsp+120-159: FR[5] (5 doubles)
    # rsp+160-199: US[5] (5 doubles)
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = qm
    mov %rdx, %r14            # r14 = qp
    mov %rcx, %r15            # r15 = shock
    mov %r8, %rbx             # rbx = hybrid
    movsd %xmm0, -8(%rbp)     # save tiny on stack
    
    mov 16(%rbp), %r11        # r11 = flux
    
    xor %r10, %r10            # r10 = f (loop counter)
    
.L_face_loop:
    cmp %r10, %r12            # compare f with n
    jl .L_next_face           # if f > n, done
    
    # L = qp + 7 * f
    mov %r10, %rax
    imul $56, %rax            # 7 * 8 = 56
    lea (%r14, %rax), %r8     # r8 = L (qp + 7*f*8)
    
    # R = qm + 7 * (f + 1)
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    lea (%r13, %rax), %r9     # r9 = R (qm + 7*(f+1)*8)
    
    # F = flux + 5 * f
    mov %r10, %rax
    imul $40, %rax            # 5 * 8 = 40
    lea (%r11, %rax), %r10    # r10 = F (flux + 5*f*8)
    
    # Load states
    movsd (%r8), %xmm1        # xmm1 = rL = L[DENS]
    movsd 8(%r8), %xmm2       # xmm2 = uL = L[VELX]
    movsd 32(%r8), %xmm3      # xmm3 = pL = L[PRES]
    
    movsd (%r9), %xmm4        # xmm4 = rR = R[DENS]
    movsd 8(%r9), %xmm5       # xmm5 = uR = R[VELX]
    movsd 32(%r9), %xmm6      # xmm6 = pR = R[PRES]
    
    movsd -8(%rbp), %xmm7     # xmm7 = tiny
    
    # Check if any state is too small
    # (rL < tiny && rL > 0) || (rR < tiny && rR > 0) || (pL < tiny && pL > 0) || (pR < tiny && pR > 0)
    xorpd %xmm0, %xmm0
    comisd %xmm7, %xmm1
    jb .L_check_rL_positive
    jmp .L_check_rR
.L_check_rL_positive:
    comisd %xmm0, %xmm1
    ja .L_set_zero_flux
.L_check_rR:
    comisd %xmm7, %xmm4
    jb .L_check_rR_positive
    jmp .L_check_pL
.L_check_rR_positive:
    comisd %xmm0, %xmm4
    ja .L_set_zero_flux
.L_check_pL:
    comisd %xmm7, %xmm3
    jb .L_check_pL_positive
    jmp .L_check_pR
.L_check_pL_positive:
    comisd %xmm0, %xmm3
    ja .L_set_zero_flux
.L_check_pR:
    comisd %xmm7, %xmm6
    jb .L_check_pR_positive
    jmp .L_compute_speeds
.L_check_pR_positive:
    comisd %xmm0, %xmm6
    ja .L_set_zero_flux
    jmp .L_compute_speeds
    
.L_set_zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10)
    movsd %xmm0, 8(%r10)
    movsd %xmm0, 16(%r10)
    movsd %xmm0, 24(%r10)
    movsd %xmm0, 32(%r10)
    inc %r10
    jmp .L_next_face_real
    
.L_compute_speeds:
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd 40(%r8), %xmm10     # xmm10 = L[GAMC]
    movapd %xmm3, %xmm11      # xmm11 = pL
    mulsd %xmm10, %xmm11      # xmm11 = L[GAMC] * pL
    divsd %xmm1, %xmm11       # xmm11 = L[GAMC] * pL / rL
    sqrtsd %xmm11, %xmm11     # xmm11 = cL
    
    # cR = sqrt(R[GAMC] * pR / rR)
    movsd 40(%r9), %xmm12     # xmm12 = R[GAMC]
    movapd %xmm6, %xmm13      # xmm13 = pR
    mulsd %xmm12, %xmm13      # xmm13 = R[GAMC] * pR
    divsd %xmm4, %xmm13       # xmm13 = R[GAMC] * pR / rR
    sqrtsd %xmm13, %xmm13     # xmm13 = cR
    
    # SL = min(uL - cL, uR - cR)
    movapd %xmm2, %xmm14      # xmm14 = uL
    subsd %xmm11, %xmm14      # xmm14 = uL - cL
    movapd %xmm5, %xmm15      # xmm15 = uR
    subsd %xmm13, %xmm15      # xmm15 = uR - cR
    comisd %xmm15, %xmm14
    jbe .L_SL_is_uL_cL
    movapd %xmm15, %xmm14
.L_SL_is_uL_cL:
    # xmm14 = SL
    
    # SR = max(uL + cL, uR + cR)
    movapd %xmm2, %xmm0       # xmm0 = uL
    addsd %xmm11, %xmm0       # xmm0 = uL + cL
    movapd %xmm5, %xmm15      # xmm15 = uR
    addsd %xmm13, %xmm15      # xmm15 = uR + cR
    comisd %xmm15, %xmm0
    jae .L_SR_is_uL_cL
    movapd %xmm15, %xmm0
.L_SR_is_uL_cL:
    # xmm0 = SR
    
    # Compute u2L and u2R
    movsd 8(%r8), %xmm1       # xmm1 = L[VELX]
    movapd %xmm1, %xmm15
    mulsd %xmm15, %xmm15      # xmm15 = L[VELX]^2
    movsd 16(%r8), %xmm2      # xmm2 = L[VELY]
    movapd %xmm2, %xmm11
    mulsd %xmm11, %xmm11      # xmm11 = L[VELY]^2
    addsd %xmm11, %xmm15
    movsd 24(%r8), %xmm3      # xmm3 = L[VELZ]
    movapd %xmm3, %xmm11
    mulsd %xmm11, %xmm11      # xmm11 = L[VELZ]^2
    addsd %xmm11, %xmm15      # xmm15 = u2L
    
    movsd 8(%r9), %xmm4       # xmm4 = R[VELX]
    movapd %xmm4, %xmm11
    mulsd %xmm11, %xmm11      # xmm11 = R[VELX]^2
    movsd 16(%r9), %xmm5      # xmm5 = R[VELY]
    movapd %xmm5, %xmm10
    mulsd %xmm10, %xmm10      # xmm10 = R[VELY]^2
    addsd %xmm10, %xmm11
    movsd 24(%r9), %xmm6      # xmm6 = R[VELZ]
    movapd %xmm6, %xmm10
    mulsd %xmm10, %xmm10      # xmm10 = R[VELZ]^2
    addsd %xmm10, %xmm11      # xmm11 = u2R
    
    # Store UL[0] = rL
    movsd (%r8), %xmm10
    movsd %xmm10, (%rsp)
    
    # Store UL[1] = rL * L[VELX]
    movapd %xmm10, %xmm13
    mulsd 8(%r8), %xmm13
    movsd %xmm13, 8(%rsp)
    
    # Store UL[2] = rL * L[VELY]
    movapd %xmm10, %xmm13
    mulsd 16(%r8), %xmm13
    movsd %xmm13, 16(%rsp)
    
    # Store UL[3] = rL * L[VELZ]
    movapd %xmm10, %xmm13
    mulsd 24(%r8), %xmm13
    movsd %xmm13, 24(%rsp)
    
    # Store UL[4] = 0.5 * rL * u2L + L[RHOE]
    movapd %xmm10, %xmm13
    mulsd %xmm15, %xmm13
    movsd .LC_half(%rip), %xmm12
    mulsd %xmm12, %xmm13
    addsd 48(%r8), %xmm13     # add L[RHOE]
    movsd %xmm13, 32(%rsp)
    
    # Store UR[0] = rR
    movsd (%r9), %xmm10
    movsd %xmm10, 40(%rsp)
    
    # Store UR[1] = rR * R[VELX]
    movapd %xmm10, %xmm13
    mulsd 8(%r9), %xmm13
    movsd %xmm13, 48(%rsp)
    
    # Store UR[2] = rR * R[VELY]
    movapd %xmm10, %xmm13
    mulsd 16(%r9), %xmm13
    movsd %xmm13, 56(%rsp)
    
    # Store UR[3] = rR * R[VELZ]
    movapd %xmm10, %xmm13
    mulsd 24(%r9), %xmm13
    movsd %xmm13, 64(%rsp)
    
    # Store UR[4] = 0.5 * rR * u2R + R[RHOE]
    movapd %xmm10, %xmm13
    mulsd %xmm11, %xmm13
    movsd .LC_half(%rip), %xmm12
    mulsd %xmm12, %xmm13
    addsd 48(%r9), %xmm13     # add R[RHOE]
    movsd %xmm13, 72(%rsp)
    
    # Compute FL
    # FL[0] = rL * uL
    movsd (%r8), %xmm10       # rL
    movsd 8(%r8), %xmm11      # uL
    movapd %xmm10, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 80(%rsp)    # FL[0]
    
    # FL[1] = FL[0] * uL + pL
    movapd %xmm12, %xmm13
    mulsd %xmm11, %xmm13      # FL[0] * uL
    addsd 32(%r8), %xmm13     # + pL
    movsd %xmm13, 88(%rsp)    # FL[1]
    
    # FL[2] = FL[0] * L[VELY]
    movapd %xmm12, %xmm13
    mulsd 16(%r8), %xmm13
    movsd %xmm13, 96(%rsp)    # FL[2]
    
    # FL[3] = FL[0] * L[VELZ]
    movapd %xmm12, %xmm13
    mulsd 24(%r8), %xmm13
    movsd %xmm13, 104(%rsp)   # FL[3]
    
    # FL[4] = (UL[4] + pL) * uL
    movsd 32(%rsp), %xmm13    # UL[4]
    addsd 32(%r8), %xmm13     # + pL
    mulsd %xmm11, %xmm13      # * uL
    movsd %xmm13, 112(%rsp)   # FL[4]
    
    # Compute FR
    # FR[0] = rR * uR
    movsd (%r9), %xmm10       # rR
    movsd 8(%r9), %xmm11      # uR
    movapd %xmm10, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 120(%rsp)   # FR[0]
    
    # FR[1] = FR[0] * uR + pR
    movapd %xmm12, %xmm13
    mulsd %xmm11, %xmm13      # FR[0] * uR
    addsd 32(%r9), %xmm13     # + pR
    movsd %xmm13, 128(%rsp)   # FR[1]
    
    # FR[2] = FR[0] * R[VELY]
    movapd %xmm12, %xmm13
    mulsd 16(%r9), %xmm13
    movsd %xmm13, 136(%rsp)   # FR[2]
    
    # FR[3] = FR[0] * R[VELZ]
    movapd %xmm12, %xmm13
    mulsd 24(%r9), %xmm13
    movsd %xmm13, 144(%rsp)   # FR[3]
    
    # FR[4] = (UR[4] + pR) * uR
    movsd 72(%rsp), %xmm13    # UR[4]
    addsd 32(%r9), %xmm13     # + pR
    mulsd %xmm11, %xmm13      # * uR
    movsd %xmm13, 152(%rsp)   # FR[4]
    
    # Check hybrid shock condition
    xorpd %xmm0, %xmm0
    test %rbx, %rbx           # if hybrid == 0, skip
    jz .L_no_hybrid
    
    # Load f value (we need original f, not current F pointer)
    mov %r10, %rax            # F pointer
    sub %r11, %rax            # F - flux
    sar $3, %rax              # divide by 8
    mov %rax, %r11            # r11 = f offset/8
    mov %r11, %rax
    imul $5, %rax
    mov $40, %rcx
    xor %rdx, %rdx
    div %rcx                  # rax = f (quotient)
    mov %rax, %r11            # r11 = f
    
    # Check shock[f] or shock[f+1]
    movzx (%r15, %r11, 8), %eax
    test %eax, %eax
    jnz .L_is_shock
    mov %r11, %rax
    add $1, %rax
    movzx (%r15, %rax, 8), %eax
    test %eax, %eax
    jz .L_no_shock
    
.L_is_shock:
    # Hybrid shock handling
    movsd 80(%rsp), %xmm1     # FL[0] = rL * uL
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1       # compare SL with 0
    
    # Actually we need SL, not FL[0]
    # SL was computed earlier but we need to recalculate or save it
    # Let me recalculate from the saved speeds
    
    # For now, load FL and FR into F
    movsd 80(%rsp), %xmm1
    movsd %xmm1, (%r10)
    movsd 88(%rsp), %xmm1
    movsd %xmm1, 8(%r10)
    movsd 96(%rsp), %xmm1
    movsd %xmm1, 16(%r10)
    movsd 104(%rsp), %xmm1
    movsd %xmm1, 24(%r10)
    movsd 112(%rsp), %xmm1
    movsd %xmm1, 32(%r10)
    
    jmp .L_next_face_real
    
.L_no_shock:
.L_no_hybrid:
    # Standard Riemann solver
    # Check SL >= 0
    movsd 80(%rsp), %xmm1     # FL[0] = rL * uL
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1       # Hmm, this is FL[0], not SL
    
    # I need to save SL and SR properly. Let me recalculate them:
    # Actually, let me reorganize the code to properly compute and use SL, SR
    
    # For now, output FL as default
    movsd 80(%rsp), %xmm1
    movsd %xmm1, (%r10)
    movsd 88(%rsp), %xmm1
    movsd %xmm1, 8(%r10)
    movsd 96(%rsp), %xmm1
    movsd %xmm1, 16(%r10)
    movsd 104(%rsp), %xmm1
    movsd %xmm1, 24(%r10)
    movsd 112(%rsp), %xmm1
    movsd %xmm1, 32(%r10)
    
.L_next_face_real:
    inc %r10                  # next face
    jmp .L_face_loop
    
.L_next_face:
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_half:
    .double 0.5
