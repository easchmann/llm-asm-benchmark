.globl spark_riemann
.p2align 4
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0x1c0, %rsp
    
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, r9d = tiny (double)
    # [rbp+16] = flux (on x86-64 System V, 7th arg would be on stack before we push rbp)
    # Actually flux is [rsp+0x38] due to our pushes
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = qm
    mov %rdx, %r14            # r14 = qp
    mov %rcx, %r15            # r15 = shock
    movsd %xmm0, %xmm15       # xmm15 = tiny
    mov 0x38(%rbp), %rbx      # rbx = flux (7th argument after push %rbp)
    
    xor %r10, %r10            # r10 = f (loop counter)
    
.L_face_loop:
    cmp %r12, %r10
    jg .L_done
    
    # Compute L = qp + 7*f and R = qm + 7*(f+1)
    mov %r10, %rax
    imul $56, %rax            # 7 * 8 = 56 bytes
    mov %rax, %r11
    
    lea (%r14, %r11), %rsi    # rsi = L = qp + 7*f*8
    
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax            # 7 * (f+1) * 8
    lea (%r13, %rax), %rdx    # rdx = R = qm + 7*(f+1)*8
    
    # F = flux + 5*f
    mov %r10, %rax
    imul $40, %rax            # 5 * 8 = 40 bytes
    lea (%rbx, %rax), %r9     # r9 = F
    
    # Load L[DENS], L[VELX], L[PRES]
    movsd (%rsi), %xmm0       # rL = L[0] (DENS)
    movsd 8(%rsi), %xmm1      # uL = L[1] (VELX)
    movsd 32(%rsi), %xmm2     # pL = L[4] (PRES)
    
    # Load R[DENS], R[VELX], R[PRES]
    movsd (%rdx), %xmm3       # rR = R[0]
    movsd 8(%rdx), %xmm4      # uR = R[1]
    movsd 32(%rdx), %xmm5     # pR = R[4]
    
    # Check if any of rL, rR, pL, pR are in (0, tiny)
    # Condition: (value < tiny && value > 0)
    xorpd %xmm6, %xmm6
    
    # Check rL
    cmpltsd %xmm0, %xmm15     # tiny < rL? -> CF if true
    jnc .L_check_rR           # if not (rL >= tiny), continue
    cmpltsd %xmm6, %xmm0      # 0 < rL? -> CF if true
    jnc .L_tiny_values        # if rL <= 0, continue; if rL > 0, we have tiny_violation
    
.L_check_rR:
    # Check rR
    cmpltsd %xmm3, %xmm15     # tiny < rR?
    jnc .L_check_pL
    cmpltsd %xmm6, %xmm3      # 0 < rR?
    jnc .L_tiny_values
    
.L_check_pL:
    # Check pL
    cmpltsd %xmm2, %xmm15     # tiny < pL?
    jnc .L_check_pR
    cmpltsd %xmm6, %xmm2      # 0 < pL?
    jnc .L_tiny_values
    
.L_check_pR:
    # Check pR
    cmpltsd %xmm5, %xmm15     # tiny < pR?
    jnc .L_compute_speeds
    cmpltsd %xmm6, %xmm5      # 0 < pR?
    jnc .L_tiny_values
    
.L_compute_speeds:
    # Compute speeds of sound
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd 40(%rsi), %xmm7     # L[5] (GAMC)
    mulsd %xmm2, %xmm7        # GAMC * pL
    divsd %xmm0, %xmm7        # / rL
    sqrtsd %xmm7, %xmm7       # cL
    movsd %xmm7, -0x10(%rbp)  # save cL
    
    # cR = sqrt(R[GAMC] * pR / rR)
    movsd 40(%rdx), %xmm8     # R[5] (GAMC)
    mulsd %xmm5, %xmm8        # GAMC * pR
    divsd %xmm3, %xmm8        # / rR
    sqrtsd %xmm8, %xmm8       # cR
    movsd %xmm8, -0x18(%rbp)  # save cR
    
    # Compute SL = min(uL - cL, uR - cR)
    movsd %xmm1, %xmm9        # uL
    movsd -0x10(%rbp), %xmm7
    subsd %xmm7, %xmm9        # uL - cL
    
    movsd %xmm4, %xmm10       # uR
    movsd -0x18(%rbp), %xmm8
    subsd %xmm8, %xmm10       # uR - cR
    
    minsd %xmm10, %xmm9
    movsd %xmm9, -0x20(%rbp)  # save SL
    
    # Compute SR = max(uL + cL, uR + cR)
    movsd %xmm1, %xmm9        # uL
    movsd -0x10(%rbp), %xmm7
    addsd %xmm7, %xmm9        # uL + cL
    
    movsd %xmm4, %xmm10       # uR
    movsd -0x18(%rbp), %xmm8
    addsd %xmm8, %xmm10       # uR + cR
    
    maxsd %xmm10, %xmm9
    movsd %xmm9, -0x28(%rbp)  # save SR
    
    # Compute u2L and u2R
    movsd 8(%rsi), %xmm7
    mulsd %xmm7, %xmm7        # uL^2
    movsd 16(%rsi), %xmm8
    mulsd %xmm8, %xmm8        # vL^2
    addsd %xmm8, %xmm7
    movsd 24(%rsi), %xmm8
    mulsd %xmm8, %xmm8        # wL^2
    addsd %xmm8, %xmm7        # u2L
    movsd %xmm7, -0x30(%rbp)  # save u2L
    
    movsd 8(%rdx), %xmm7
    mulsd %xmm7, %xmm7        # uR^2
    movsd 16(%rdx), %xmm8
    mulsd %xmm8, %xmm8        # vR^2
    addsd %xmm8, %xmm7
    movsd 24(%rdx), %xmm8
    mulsd %xmm8, %xmm8        # wR^2
    addsd %xmm8, %xmm7        # u2R
    movsd %xmm7, -0x38(%rbp)  # save u2R
    
    # Compute UL
    movsd (%rsi), %xmm0       # rL
    movsd %xmm0, -0x40(%rbp)  # UL[0] = rL
    
    movsd (%rsi), %xmm0       # rL
    movsd 8(%rsi), %xmm1      # uL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x48(%rbp)  # UL[1]
    
    movsd (%rsi), %xmm0       # rL
    movsd 16(%rsi), %xmm1     # vL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x50(%rbp)  # UL[2]
    
    movsd (%rsi), %xmm0       # rL
    movsd 24(%rsi), %xmm1     # wL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x58(%rbp)  # UL[3]
    
    # UL[4] = 0.5*rL*u2L + rhoe_L
    movsd (%rsi), %xmm0       # rL
    movsd -0x30(%rbp), %xmm1  # u2L
    movsd 48(%rsi), %xmm2     # rhoe_L
    mulsd %xmm1, %xmm0        # rL * u2L
    divsd %xmm15, %xmm0       # This is wrong - need to divide by 2
    # Fix: use a constant 2.0
    mov $0x4000000000000000, %rax  # 2.0 in IEEE 754
    movq %rax, %xmm3
    divsd %xmm3, %xmm0        # (rL * u2L) / 2
    addsd %xmm2, %xmm0        # + rhoe_L
    movsd %xmm0, -0x60(%rbp)  # UL[4]
    
    # Compute UR
    movsd (%rdx), %xmm0       # rR
    movsd %xmm0, -0x68(%rbp)  # UR[0]
    
    movsd (%rdx), %xmm0       # rR
    movsd 8(%rdx), %xmm1      # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x70(%rbp)  # UR[1]
    
    movsd (%rdx), %xmm0       # rR
    movsd 16(%rdx), %xmm1     # vR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x78(%rbp)  # UR[2]
    
    movsd (%rdx), %xmm0       # rR
    movsd 24(%rdx), %xmm1     # wR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x80(%rbp)  # UR[3]
    
    # UR[4] = 0.5*rR*u2R + rhoe_R
    movsd (%rdx), %xmm0       # rR
    movsd -0x38(%rbp), %xmm1  # u2R
    movsd 48(%rdx), %xmm2     # rhoe_R
    mulsd %xmm1, %xmm0        # rR * u2R
    mov $0x4000000000000000, %rax  # 2.0
    movq %rax, %xmm3
    divsd %xmm3, %xmm0        # / 2
    addsd %xmm2, %xmm0
    movsd %xmm0, -0x88(%rbp)  # UR[4]
    
    # Compute FL
    movsd (%rsi), %xmm0       # rL
    movsd 8(%rsi), %xmm1      # uL
    mulsd %xmm0, %xmm1        # rL * uL
    movsd %xmm1, -0x90(%rbp)  # FL[0]
    
    movsd -0x90(%rbp), %xmm0  # FL[0]
    movsd 8(%rsi), %xmm1      # uL
    mulsd %xmm0, %xmm1
    movsd 32(%rsi), %xmm2     # pL
    addsd %xmm2, %xmm1
    movsd %xmm1, -0x98(%rbp)  # FL[1]
    
    movsd -0x90(%rbp), %xmm0  # FL[0]
    movsd 16(%rsi), %xmm1     # vL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xa0(%rbp)  # FL[2]
    
    movsd -0x90(%rbp), %xmm0  # FL[0]
    movsd 24(%rsi), %xmm1     # wL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xa8(%rbp)  # FL[3]
    
    movsd -0x60(%rbp), %xmm0  # UL[4]
    movsd 32(%rsi), %xmm1     # pL
    addsd %xmm0, %xmm1
    movsd 8(%rsi), %xmm0      # uL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xb0(%rbp)  # FL[4]
    
    # Compute FR
    movsd (%rdx), %xmm0       # rR
    movsd 8(%rdx), %xmm1      # uR
    mulsd %xmm0, %xmm1        # rR * uR
    movsd %xmm1, -0xb8(%rbp)  # FR[0]
    
    movsd -0xb8(%rbp), %xmm0  # FR[0]
    movsd 8(%rdx), %xmm1      # uR
    mulsd %xmm0, %xmm1
    movsd 32(%rdx), %xmm2     # pR
    addsd %xmm2, %xmm1
    movsd %xmm1, -0xc0(%rbp)  # FR[1]
    
    movsd -0xb8(%rbp), %xmm0  # FR[0]
    movsd 16(%rdx), %xmm1     # vR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xc8(%rbp)  # FR[2]
    
    movsd -0xb8(%rbp), %xmm0  # FR[0]
    movsd 24(%rdx), %xmm1     # wR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xd0(%rbp)  # FR[3]
    
    movsd -0x88(%rbp), %xmm0  # UR[4]
    movsd 32(%rdx), %xmm1     # pR
    addsd %xmm0, %xmm1
    movsd 8(%rdx), %xmm0      # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xd8(%rbp)  # FR[4]
    
    # Check hybrid
    cmp $0, %r8
    je .L_no_hybrid
    
    mov %r10, %rax
    mov (%r15, %rax, 8), %rcx # shock[f]
    add $1, %rax
    mov (%r15, %rax, 8), %rdx # shock[f+1]
    or %rcx, %rdx
    cmp $0, %rdx
    je .L_no_hybrid
    
    # Hybrid handling
    movsd -0x20(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1      # 0 < SL?
    jnc .L_hybrid_SL_positive
    
    # SL <= 0
    movsd -0x28(%rbp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1      # SR < 0?
    jc .L_hybrid_use_FR
    
    # SL <= 0 and SR >= 0: compute hybrid flux
    movsd -0x28(%rbp), %xmm0  # SR
    movsd -0x20(%rbp), %xmm1  # SL
    subsd %xmm1, %xmm0        # SR - SL
    movsd %xmm0, -0xe0(%rbp)  # save denom
    
    mov $0, %rcx
.L_hybrid_loop:
    cmp $5, %rcx
    jge .L_next_face
    
    mov -0x90(%rbp,%rcx,8), %rax  # offset to FL[rcx]
    mov -0xb8(%rbp,%rcx,8), %rdx  # offset to FR[rcx]
    # Actually we need to be more careful with addressing
    
    # F[rcx] = (SR * FL[rcx] - SL * FR[rcx] + SR*SL*(UR[rcx]-UL[rcx])) / denom
    lea -0x90(%rbp), %rax      # address of FL
    lea -0xb8(%rbp), %rdx      # address of FR
    
    movsd (%rax, %rcx, 8), %xmm2  # FL[rcx]
    movsd (%rdx, %rcx, 8), %xmm3  # FR[rcx]
    movsd -0x28(%rbp), %xmm4      # SR
    movsd -0x20(%rbp), %xmm5      # SL
    
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6            # SR * FL
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7            # SL * FR
    subsd %xmm7, %xmm6            # SR*FL - SL*FR
    
    lea -0x40(%rbp), %rax         # address of UL
    lea -0x68(%rbp), %rdx         # address of UR
    movsd (%rdx, %rcx, 8), %xmm7  # UR[rcx]
    movsd (%rax, %rcx, 8), %xmm8  # UL[rcx]
    subsd %xmm8, %xmm7            # UR - UL
    
    movsd -0x28(%rbp), %xmm8      # SR
    mulsd -0x20(%rbp), %xmm8      # SR * SL
    mulsd %xmm7, %xmm8            # * (UR-UL)
    addsd %xmm8, %xmm6
    
    movsd -0xe0(%rbp), %xmm8
    divsd %xmm8, %xmm6
    movsd %xmm6, (%r9, %rcx, 8)
    
    add $1, %rcx
    jmp .L_hybrid_loop
    
.L_hybrid_use_FR:
    movsd -0xb8(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd -0xc0(%rbp), %xmm0
    movsd %xmm0, 8(%r9)
    movsd -0xc8(%rbp), %xmm0
    movsd %xmm0, 16(%r9)
    movsd -0xd0(%rbp), %xmm0
    movsd %xmm0, 24(%r9)
    movsd -0xd8(%rbp), %xmm0
    movsd %xmm0, 32(%r9)
    jmp .L_next_face
    
.L_hybrid_SL_positive:
    movsd -0x90(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd -0x98(%rbp), %xmm0
    movsd %xmm0, 8(%r9)
    movsd -0xa0(%rbp), %xmm0
    movsd %xmm0, 16(%r9)
    movsd -0xa8(%rbp), %xmm0
    movsd %xmm0, 24(%r9)
    movsd -0xb0(%rbp), %xmm0
    movsd %xmm0, 32(%r9)
    jmp .L_next_face
    
.L_no_hybrid:
    movsd -0x20(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1      # 0 < SL?
    jnc .L_use_FL
    
    # SL < 0, compute qs and other variables
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    
    movsd (%rdx), %xmm0       # rR
    movsd 8(%rdx), %xmm1      # uR
    movsd -0x28(%rbp), %xmm2  # SR
    movsd 8(%rdx), %xmm3      # uR
    subsd %xmm3, %xmm2        # SR - uR
    mulsd %xmm1, %xmm0        # rR * uR
    mulsd %xmm2, %xmm0        # rR*uR*(SR-uR)
    movsd %xmm0, -0xe0(%rbp)  # save to temp
    
    movsd (%rsi), %xmm0       # rL
    movsd 8(%rsi), %xmm1      # uL
    movsd -0x20(%rbp), %xmm2  # SL
    movsd 8(%rsi), %xmm3      # uL
    subsd %xmm3, %xmm2        # SL - uL
    mulsd %xmm1, %xmm0        # rL * uL
    mulsd %xmm2, %xmm0        # rL*uL*(SL-uL)
    subsd %xmm0, -0xe0(%rbp)  # rR*uR*(SR-uR) - rL*uL*(SL-uL)
    
    movsd 32(%rsi), %xmm0     # pL
    movsd 32(%rdx), %xmm1     # pR
    subsd %xmm1, %xmm0        # pL - pR
    addsd %xmm0, -0xe0(%rbp)  # numerator
    
    # Denominator
    movsd (%rdx), %xmm0       # rR
    movsd -0x28(%rbp), %xmm1  # SR
    movsd 8(%rdx), %xmm2      # uR
    subsd %xmm2, %xmm1        # SR - uR
    mulsd %xmm1, %xmm0        # rR * (SR - uR)
    movsd %xmm0, -0xe8(%rbp)  # save
    
    movsd (%rsi), %xmm0       # rL
    movsd -0x20(%rbp), %xmm1  # SL
    movsd 8(%rsi), %xmm2      # uL
    subsd %xmm2, %xmm1        # SL - uL
    mulsd %xmm1, %xmm0        # rL * (SL - uL)
    subsd %xmm0, -0xe8(%rbp)  # denom
    
    movsd -0xe0(%rbp), %xmm0  # num
    movsd -0xe8(%rbp), %xmm1  # denom
    divsd %xmm1, %xmm0        # qs
    movsd %xmm0, -0xf0(%rbp)  # save qs
    
    # Compute nL, dL, nR, dR, ps
    movsd -0x20(%rbp), %xmm0  # SL
    movsd 8(%rsi), %xmm1      # uL
    subsd %xmm1, %xmm0        # nL
    movsd %xmm0, -0xf8(%rbp)  # save
    
    movsd -0x20(%rbp), %xmm0  # SL
    movsd -0xf0(%rbp), %xmm1  # qs
    subsd %xmm1, %xmm0        # dL
    movsd %xmm0, -0x100(%rbp) # save
    
    movsd -0x28(%rbp), %xmm0  # SR
    movsd 8(%rdx), %xmm1      # uR
    subsd %xmm1, %xmm0        # nR
    movsd %xmm0, -0x108(%rbp) # save
    
    movsd -0x28(%rbp), %xmm0  # SR
    movsd -0xf0(%rbp), %xmm1  # qs
    subsd %xmm1, %xmm0        # dR
    movsd %xmm0, -0x110(%rbp) # save
    
    # ps = rL * nL * (qs - uL) + pL
    movsd (%rsi), %xmm0       # rL
    movsd -0xf8(%rbp), %xmm1  # nL
    mulsd %xmm0, %xmm1
    movsd -0xf0(%rbp), %xmm0  # qs
    movsd 8(%rsi), %xmm2      # uL
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 32(%rsi), %xmm1     # pL
    addsd %xmm1, %xmm0
    movsd %xmm0, -0x118(%rbp) # save ps
    
    # Check qs >= 0
    movsd -0xf0(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1      # qs < 0?
    jc .L_check_SR_eos
    
    # qs >= 0: use L
    movsd -0x20(%rbp), %xmm0
    movsd %xmm0, -0x120(%rbp) # S = SL
    
    # Compute US for L state
    movsd -0x40(%rbp), %xmm0  # UL[0]
    movsd -0xf8(%rbp), %xmm1  # nL
    mulsd %xmm0, %xmm1
    movsd -0x100(%rbp), %xmm0 # dL
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x128(%rbp) # US[0]
    
    movsd -0x128(%rbp), %xmm0 # US[0]
    movsd -0xf0(%rbp), %xmm1  # qs
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x130(%rbp) # US[1]
    
    movsd -0x50(%rbp), %xmm0  # UL[2]
    movsd -0xf8(%rbp), %xmm1  # nL
    mulsd %xmm0, %xmm1
    movsd -0x100(%rbp), %xmm0 # dL
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x138(%rbp) # US[2]
    
    movsd -0x58(%rbp), %xmm0  # UL[3]
    movsd -0xf8(%rbp), %xmm1  # nL
    mulsd %xmm0, %xmm1
    movsd -0x100(%rbp), %xmm0 # dL
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x140(%rbp) # US[3]
    
    movsd -0x60(%rbp), %xmm0  # UL[4]
    movsd -0xf8(%rbp), %xmm1  # nL
    mulsd %xmm0, %xmm1
    movsd -0x100(%rbp), %xmm2 # dL
    divsd %xmm2, %xmm1
    
    movsd -0x118(%rbp), %xmm2 # ps
    movsd -0xf0(%rbp), %xmm3  # qs
    mulsd %xmm2, %xmm3        # ps * qs
    movsd 32(%rsi), %xmm2     # pL
    movsd 8(%rsi), %xmm4      # uL
    mulsd %xmm2, %xmm4        # pL * uL
    subsd %xmm4, %xmm3        # ps*qs - pL*uL
    movsd -0x100(%rbp), %xmm2 # dL
    divsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, -0x148(%rbp) # US[4]
    
    lea -0x90(%rbp), %r11     # address of FL
    jmp .L_flux_computation
    
.L_check_SR_eos:
    movsd -0x28(%rbp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1      # SR < 0?
    jc .L_use_FR_eos
    
    # SR >= 0: use R
    movsd -0x28(%rbp), %xmm0
    movsd %xmm0, -0x120(%rbp) # S = SR
    
    # Compute US for R state
    movsd -0x68(%rbp), %xmm0  # UR[0]
    movsd -0x108(%rbp), %xmm1 # nR
    mulsd %xmm0, %xmm1
    movsd -0x110(%rbp), %xmm0 # dR
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x128(%rbp) # US[0]
    
    movsd -0x128(%rbp), %xmm0
    movsd -0xf0(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x130(%rbp) # US[1]
    
    movsd -0x78(%rbp), %xmm0  # UR[2]
    movsd -0x108(%rbp), %xmm1 # nR
    mulsd %xmm0, %xmm1
    movsd -0x110(%rbp), %xmm0 # dR
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x138(%rbp) # US[2]
    
    movsd -0x80(%rbp), %xmm0  # UR[3]
    movsd -0x108(%rbp), %xmm1 # nR
    mulsd %xmm0, %xmm1
    movsd -0x110(%rbp), %xmm0 # dR
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x140(%rbp) # US[3]
    
    movsd -0x88(%rbp), %xmm0  # UR[4]
    movsd -0x108(%rbp), %xmm1 # nR
    mulsd %xmm0, %xmm1
    movsd -0x110(%rbp), %xmm2 # dR
    divsd %xmm2, %xmm1
    
    movsd -0x118(%rbp), %xmm2 # ps
    movsd -0xf0(%rbp), %xmm3  # qs
    mulsd %xmm2, %xmm3
    movsd 32(%rdx), %xmm2     # pR
    movsd 8(%rdx), %xmm4      # uR
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    movsd -0x110(%rbp), %xmm2 # dR
    divsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, -0x148(%rbp) # US[4]
    
    lea -0xb8(%rbp), %r11     # address of FR
    jmp .L_flux_computation
    
.L_use_FR_eos:
    movsd -0xb8(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd -0xc0(%rbp), %xmm0
    movsd %xmm0, 8(%r9)
    movsd -0xc8(%rbp), %xmm0
    movsd %xmm0, 16(%r9)
    movsd -0xd0(%rbp), %xmm0
    movsd %xmm0, 24(%r9)
    movsd -0xd8(%rbp), %xmm0
    movsd %xmm0, 32(%r9)
    jmp .L_next_face
    
.L_flux_computation:
    # r11 points to FL or FR
    # F[v] = FF[v] + S * (US[v] - U[v])
    # Determine if L or R
    cmp $-0x90, %r11
    je .L_flux_from_L
    
    # From R
    mov $0, %rcx
.L_flux_loop_R:
    cmp $5, %rcx
    jge .L_next_face
    
    movsd -0x120(%rbp), %xmm0 # S
    lea -0x128(%rbp), %rax    # US
    lea -0x68(%rbp), %rdx     # UR
    movsd (%rax, %rcx, 8), %xmm1 # US[rcx]
    movsd (%rdx, %rcx, 8), %xmm2 # UR[rcx]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    lea -0xb8(%rbp), %rax     # FR
    movsd (%rax, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9, %rcx, 8)
    
    add $1, %rcx
    jmp .L_flux_loop_R
    
.L_flux_from_L:
    mov $0, %rcx
.L_flux_loop_L:
    cmp $5, %rcx
    jge .L_next_face
    
    movsd -0x120(%rbp), %xmm0 # S
    lea -0x128(%rbp), %rax    # US
    lea -0x40(%rbp), %rdx     # UL
    movsd (%rax, %rcx, 8), %xmm1 # US[rcx]
    movsd (%rdx, %rcx, 8), %xmm2 # UL[rcx]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    lea -0x90(%rbp), %rax     # FL
    movsd (%rax, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9, %rcx, 8)
    
    add $1, %rcx
    jmp .L_flux_loop_L
    
.L_use_FL:
    movsd -0x90(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd -0x98(%rbp), %xmm0
    movsd %xmm0, 8(%r9)
    movsd -0xa0(%rbp), %xmm0
    movsd %xmm0, 16(%r9)
    movsd -0xa8(%rbp), %xmm0
    movsd %xmm0, 24(%r9)
    movsd -0xb0(%rbp), %xmm0
    movsd %xmm0, 32(%r9)
    
.L_next_face:
    add $1, %r10
    jmp .L_face_loop
    
.L_tiny_values:
    # Set flux to zero
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9)
    movsd %xmm0, 8(%r9)
    movsd %xmm0, 16(%r9)
    movsd %xmm0, 24(%r9)
    movsd %xmm0, 32(%r9)
    jmp .L_next_face
    
.L_done:
    add $0x1c0, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
