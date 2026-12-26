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
    sub $0x1a0, %rsp
    
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, r9 = tiny, [rsp+0x38] = flux
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = qm
    mov %rdx, %r14            # r14 = qp
    mov %rcx, %r15            # r15 = shock
    mov %r9, %rax
    movsd (%rax), %xmm7
    movsd %xmm7, -0x8(%rbp)   # save tiny
    mov 0x38(%rbp), %rbx      # rbx = flux
    
    xor %r10, %r10            # r10 = f (loop counter)
    
.L_face_loop:
    cmp %r12, %r10
    jg .L_done
    
    # Compute L = qp + 7*f and R = qm + 7*(f+1)
    mov %r10, %rax
    imul $7, %rax
    mov %rax, %r11
    add $7, %rax
    
    lea (%r14, %r11, 8), %rsi # rsi = L
    lea (%r13, %rax, 8), %rdx # rdx = R
    
    # F = flux + 5*f
    mov %r10, %rax
    imul $5, %rax
    lea (%rbx, %rax, 8), %r9  # r9 = F
    
    # Load L[DENS], L[VELX], L[PRES]
    movsd (%rsi), %xmm0       # rL = L[DENS]
    movsd 0x8(%rsi), %xmm1    # uL = L[VELX]
    movsd 0x20(%rsi), %xmm2   # pL = L[PRES]
    
    # Load R[DENS], R[VELX], R[PRES]
    movsd (%rdx), %xmm3       # rR = R[DENS]
    movsd 0x8(%rdx), %xmm4    # uR = R[VELX]
    movsd 0x20(%rdx), %xmm5   # pR = R[PRES]
    
    # Check if any of rL, rR, pL, pR are in (0, tiny)
    movsd -0x8(%rbp), %xmm6   # tiny
    
    xor %rax, %rax            # flag for tiny values
    
    # Check rL: (rL < tiny && rL > 0)
    xorpd %xmm7, %xmm7
    cmpltsd %xmm0, %xmm6      # xmm6 < xmm0? (tiny < rL)
    xorpd %xmm8, %xmm8
    cmpltsd %xmm8, %xmm0      # xmm0 > 0
    andpd %xmm6, %xmm0
    movmskpd %xmm0, %rcx
    test %rcx, %rcx
    jnz .L_tiny_values
    
    # Reload values after checks
    mov %r10, %rax
    imul $7, %rax
    mov %rax, %r11
    add $7, %rax
    
    lea (%r14, %r11, 8), %rsi # rsi = L
    lea (%r13, %rax, 8), %rdx # rdx = R
    
    movsd (%rsi), %xmm0       # rL
    movsd 0x8(%rsi), %xmm1    # uL
    movsd 0x20(%rsi), %xmm2   # pL
    movsd (%rdx), %xmm3       # rR
    movsd 0x8(%rdx), %xmm4    # uR
    movsd 0x20(%rdx), %xmm5   # pR
    
    # Check rR
    movsd -0x8(%rbp), %xmm6   # tiny
    xorpd %xmm7, %xmm7
    cmpltsd %xmm3, %xmm6
    xorpd %xmm8, %xmm8
    cmpltsd %xmm8, %xmm3
    andpd %xmm6, %xmm3
    movmskpd %xmm3, %rcx
    test %rcx, %rcx
    jnz .L_tiny_values
    
    # Check pL
    movsd -0x8(%rbp), %xmm6   # tiny
    movsd (%rsi), %xmm0
    movsd 0x20(%rsi), %xmm2
    xorpd %xmm7, %xmm7
    cmpltsd %xmm2, %xmm6
    xorpd %xmm8, %xmm8
    cmpltsd %xmm8, %xmm2
    andpd %xmm6, %xmm2
    movmskpd %xmm2, %rcx
    test %rcx, %rcx
    jnz .L_tiny_values
    
    # Check pR
    movsd -0x8(%rbp), %xmm6   # tiny
    movsd 0x20(%rdx), %xmm5
    xorpd %xmm7, %xmm7
    cmpltsd %xmm5, %xmm6
    xorpd %xmm8, %xmm8
    cmpltsd %xmm8, %xmm5
    andpd %xmm6, %xmm5
    movmskpd %xmm5, %rcx
    test %rcx, %rcx
    jnz .L_tiny_values
    
    # Reload values after checks
    mov %r10, %rax
    imul $7, %rax
    mov %rax, %r11
    add $7, %rax
    
    lea (%r14, %r11, 8), %rsi # rsi = L
    lea (%r13, %rax, 8), %rdx # rdx = R
    
    movsd (%rsi), %xmm0       # rL
    movsd 0x8(%rsi), %xmm1    # uL
    movsd 0x20(%rsi), %xmm2   # pL
    movsd (%rdx), %xmm3       # rR
    movsd 0x8(%rdx), %xmm4    # uR
    movsd 0x20(%rdx), %xmm5   # pR
    
    # Compute speeds of sound
    movsd 0x28(%rsi), %xmm7   # L[GAMC]
    mulsd %xmm2, %xmm7        # L[GAMC] * pL
    divsd %xmm0, %xmm7        # / rL
    sqrtsd %xmm7, %xmm7       # cL
    movsd %xmm7, -0x10(%rbp)  # save cL
    
    movsd 0x28(%rdx), %xmm8   # R[GAMC]
    mulsd %xmm5, %xmm8        # R[GAMC] * pR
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
    movsd 0x8(%rsi), %xmm7
    mulsd %xmm7, %xmm7        # uL^2
    movsd 0x10(%rsi), %xmm8
    mulsd %xmm8, %xmm8        # vL^2
    addsd %xmm8, %xmm7
    movsd 0x18(%rsi), %xmm8
    mulsd %xmm8, %xmm8        # wL^2
    addsd %xmm8, %xmm7        # u2L
    movsd %xmm7, -0x30(%rbp)  # save u2L
    
    movsd 0x8(%rdx), %xmm7
    mulsd %xmm7, %xmm7        # uR^2
    movsd 0x10(%rdx), %xmm8
    mulsd %xmm8, %xmm8        # vR^2
    addsd %xmm8, %xmm7
    movsd 0x18(%rdx), %xmm8
    mulsd %xmm8, %xmm8        # wR^2
    addsd %xmm8, %xmm7        # u2R
    movsd %xmm7, -0x38(%rbp)  # save u2R
    
    # Compute UL and UR
    movsd (%rsi), %xmm0       # rL
    movsd %xmm0, -0x40(%rbp)  # UL[0] = rL
    
    movsd (%rsi), %xmm0       # rL
    movsd 0x8(%rsi), %xmm1    # uL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x48(%rbp)  # UL[1] = rL * uL
    
    movsd (%rsi), %xmm0       # rL
    movsd 0x10(%rsi), %xmm1   # vL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x50(%rbp)  # UL[2] = rL * vL
    
    movsd (%rsi), %xmm0       # rL
    movsd 0x18(%rsi), %xmm1   # wL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x58(%rbp)  # UL[3] = rL * wL
    
    movsd (%rsi), %xmm0       # rL
    movsd -0x30(%rbp), %xmm1  # u2L
    movsd 0x30(%rsi), %xmm2   # rhoe_L
    mulsd %xmm1, %xmm0        # rL * u2L
    addsd %xmm2, %xmm0
    # Divide by 2 by shifting the exponent - just use division approach instead
    movsd %xmm0, %xmm3
    # Actually, compute 0.5 * rL * u2L as (rL * u2L) / 2
    # We'll use addsd with itself halved - simpler: compute it as rL*(u2L/2)
    # Let's restructure: store UL[4] = 0.5*rL*u2L + rhoe_L
    # Compute by: tmp = rL; tmp /= 2; tmp *= u2L; tmp += rhoe_L
    movsd (%rsi), %xmm0       # rL
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3        # 2*rL
    movsd -0x30(%rbp), %xmm1  # u2L
    movsd 0x30(%rsi), %xmm2   # rhoe_L
    mulsd %xmm1, %xmm0        # rL * u2L
    divsd %xmm3, %xmm0        # (rL * u2L) / 2
    addsd %xmm2, %xmm0        # + rhoe_L
    movsd %xmm0, -0x60(%rbp)  # UL[4]
    
    movsd (%rdx), %xmm0       # rR
    movsd %xmm0, -0x68(%rbp)  # UR[0] = rR
    
    movsd (%rdx), %xmm0       # rR
    movsd 0x8(%rdx), %xmm1    # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x70(%rbp)  # UR[1] = rR * uR
    
    movsd (%rdx), %xmm0       # rR
    movsd 0x10(%rdx), %xmm1   # vR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x78(%rbp)  # UR[2] = rR * vR
    
    movsd (%rdx), %xmm0       # rR
    movsd 0x18(%rdx), %xmm1   # wR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x80(%rbp)  # UR[3] = rR * wR
    
    movsd (%rdx), %xmm0       # rR
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3        # 2*rR
    movsd -0x38(%rbp), %xmm1  # u2R
    movsd 0x30(%rdx), %xmm2   # rhoe_R
    mulsd %xmm1, %xmm0        # rR * u2R
    divsd %xmm3, %xmm0        # (rR * u2R) / 2
    addsd %xmm2, %xmm0        # + rhoe_R
    movsd %xmm0, -0x88(%rbp)  # UR[4]
    
    # Compute FL
    movsd (%rsi), %xmm0       # rL
    movsd 0x8(%rsi), %xmm1    # uL
    mulsd %xmm0, %xmm1        # rL * uL
    movsd %xmm1, -0x90(%rbp)  # FL[0]
    
    movsd -0x90(%rbp), %xmm0  # FL[0]
    movsd 0x8(%rsi), %xmm1    # uL
    mulsd %xmm0, %xmm1
    movsd 0x20(%rsi), %xmm2   # pL
    addsd %xmm2, %xmm1
    movsd %xmm1, -0x98(%rbp)  # FL[1]
    
    movsd -0x90(%rbp), %xmm0  # FL[0]
    movsd 0x10(%rsi), %xmm1   # vL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xa0(%rbp)  # FL[2]
    
    movsd -0x90(%rbp), %xmm0  # FL[0]
    movsd 0x18(%rsi), %xmm1   # wL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xa8(%rbp)  # FL[3]
    
    movsd -0x60(%rbp), %xmm0  # UL[4]
    movsd 0x20(%rsi), %xmm1   # pL
    addsd %xmm0, %xmm1
    movsd 0x8(%rsi), %xmm0    # uL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xb0(%rbp)  # FL[4]
    
    # Compute FR
    movsd (%rdx), %xmm0       # rR
    movsd 0x8(%rdx), %xmm1    # uR
    mulsd %xmm0, %xmm1        # rR * uR
    movsd %xmm1, -0xb8(%rbp)  # FR[0]
    
    movsd -0xb8(%rbp), %xmm0  # FR[0]
    movsd 0x8(%rdx), %xmm1    # uR
    mulsd %xmm0, %xmm1
    movsd 0x20(%rdx), %xmm2   # pR
    addsd %xmm2, %xmm1
    movsd %xmm1, -0xc0(%rbp)  # FR[1]
    
    movsd -0xb8(%rbp), %xmm0  # FR[0]
    movsd 0x10(%rdx), %xmm1   # vR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xc8(%rbp)  # FR[2]
    
    movsd -0xb8(%rbp), %xmm0  # FR[0]
    movsd 0x18(%rdx), %xmm1   # wR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xd0(%rbp)  # FR[3]
    
    movsd -0x88(%rbp), %xmm0  # UR[4]
    movsd 0x20(%rdx), %xmm1   # pR
    addsd %xmm0, %xmm1
    movsd 0x8(%rdx), %xmm0    # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0xd8(%rbp)  # FR[4]
    
    # Check hybrid and shock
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
    cmpltsd %xmm1, %xmm0
    je .L_hybrid_SL_positive
    
    # SL <= 0
    movsd -0x28(%rbp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    jne .L_hybrid_use_FR
    
    # SL <= 0 and SR >= 0: compute hybrid flux
    movsd -0x28(%rbp), %xmm0  # SR
    movsd -0x20(%rbp), %xmm1  # SL
    subsd %xmm1, %xmm0        # SR - SL
    
    movsd -0x90(%rbp), %xmm2  # FL[0]
    movsd -0xb8(%rbp), %xmm3  # FR[0]
    movsd -0x20(%rbp), %xmm6  # SL
    movsd -0x28(%rbp), %xmm7  # SR
    movsd %xmm2, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm7, %xmm2
    mulsd %xmm6, %xmm3
    subsd %xmm3, %xmm2
    movsd -0x68(%rbp), %xmm3  # UR[0]
    movsd -0x40(%rbp), %xmm8  # UL[0]
    subsd %xmm8, %xmm3
    mulsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm2
    divsd %xmm0, %xmm2
    movsd %xmm2, (%r9)
    
    movsd -0x98(%rbp), %xmm2  # FL[1]
    movsd -0xc0(%rbp), %xmm3  # FR[1]
    movsd -0x20(%rbp), %xmm6  # SL
    movsd -0x28(%rbp), %xmm7  # SR
    mulsd %xmm7, %xmm2
    mulsd %xmm6, %xmm3
    subsd %xmm3, %xmm2
    movsd -0x70(%rbp), %xmm3  # UR[1]
    movsd -0x48(%rbp), %xmm8  # UL[1]
    subsd %xmm8, %xmm3
    movsd %xmm6, %xmm9
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm2
    movsd -0x28(%rbp), %xmm0  # SR
    movsd -0x20(%rbp), %xmm1  # SL
    subsd %xmm1, %xmm0
    divsd %xmm0, %xmm2
    movsd %xmm2, 0x8(%r9)
    
    movsd -0xa0(%rbp), %xmm2  # FL[2]
    movsd -0xc8(%rbp), %xmm3  # FR[2]
    movsd -0x20(%rbp), %xmm6  # SL
    movsd -0x28(%rbp), %xmm7  # SR
    mulsd %xmm7, %xmm2
    mulsd %xmm6, %xmm3
    subsd %xmm3, %xmm2
    movsd -0x78(%rbp), %xmm3  # UR[2]
    movsd -0x50(%rbp), %xmm8  # UL[2]
    subsd %xmm8, %xmm3
    movsd %xmm6, %xmm9
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm2
    movsd -0x28(%rbp), %xmm0  # SR
    movsd -0x20(%rbp), %xmm1  # SL
    subsd %xmm1, %xmm0
    divsd %xmm0, %xmm2
    movsd %xmm2, 0x10(%r9)
    
    movsd -0xa8(%rbp), %xmm2  # FL[3]
    movsd -0xd0(%rbp), %xmm3  # FR[3]
    movsd -0x20(%rbp), %xmm6  # SL
    movsd -0x28(%rbp), %xmm7  # SR
    mulsd %xmm7, %xmm2
    mulsd %xmm6, %xmm3
    subsd %xmm3, %xmm2
    movsd -0x80(%rbp), %xmm3  # UR[3]
    movsd -0x58(%rbp), %xmm8  # UL[3]
    subsd %xmm8, %xmm3
    movsd %xmm6, %xmm9
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm2
    movsd -0x28(%rbp), %xmm0  # SR
    movsd -0x20(%rbp), %xmm1  # SL
    subsd %xmm1, %xmm0
    divsd %xmm0, %xmm2
    movsd %xmm2, 0x18(%r9)
    
    movsd -0xb0(%rbp), %xmm2  # FL[4]
    movsd -0xd8(%rbp), %xmm3  # FR[4]
    movsd -0x20(%rbp), %xmm6  # SL
    movsd -0x28(%rbp), %xmm7  # SR
    mulsd %xmm7, %xmm2
    mulsd %xmm6, %xmm3
    subsd %xmm3, %xmm2
    movsd -0x88(%rbp), %xmm3  # UR[4]
    movsd -0x60(%rbp), %xmm8  # UL[4]
    subsd %xmm8, %xmm3
    movsd %xmm6, %xmm9
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm2
    movsd -0x28(%rbp), %xmm0  # SR
    movsd -0x20(%rbp), %xmm1  # SL
    subsd %xmm1, %xmm0
    divsd %xmm0, %xmm2
    movsd %xmm2, 0x20(%r9)
    
    jmp .L_next_face
    
.L_hybrid_use_FR:
    movsd -0xb8(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd -0xc0(%rbp), %xmm0
    movsd %xmm0, 0x8(%r9)
    movsd -0xc8(%rbp), %xmm0
    movsd %xmm0, 0x10(%r9)
    movsd -0xd0(%rbp), %xmm0
    movsd %xmm0, 0x18(%r9)
    movsd -0xd8(%rbp), %xmm0
    movsd %xmm0, 0x20(%r9)
    jmp .L_next_face
    
.L_hybrid_SL_positive:
    movsd -0x90(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd -0x98(%rbp), %xmm0
    movsd %xmm0, 0x8(%r9)
    movsd -0xa0(%rbp), %xmm0
    movsd %xmm0, 0x10(%r9)
    movsd -0xa8(%rbp), %xmm0
    movsd %xmm0, 0x18(%r9)
    movsd -0xb0(%rbp), %xmm0
    movsd %xmm0, 0x20(%r9)
    jmp .L_next_face
    
.L_no_hybrid:
    movsd -0x20(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    je .L_use_FL
    
    # SL < 0, compute qs and other variables
    movsd (%rdx), %xmm0       # rR
    movsd 0x8(%rdx), %xmm1    # uR
    mulsd %xmm0, %xmm1        # rR * uR
    movsd -0x28(%rbp), %xmm2  # SR
    movsd 0x8(%rdx), %xmm3    # uR
    subsd %xmm3, %xmm2        # SR - uR
    mulsd %xmm2, %xmm1        # rR * uR * (SR - uR)
    
    movsd (%rsi), %xmm2       # rL
    movsd 0x8(%rsi), %xmm3    # uL
    mulsd %xmm2, %xmm3        # rL * uL
    movsd -0x20(%rbp), %xmm4  # SL
    movsd 0x8(%rsi), %xmm5    # uL
    subsd %xmm5, %xmm4        # SL - uL
    mulsd %xmm4, %xmm3        # rL * uL * (SL - uL)
    
    subsd %xmm3, %xmm1        # rR*uR*(SR-uR) - rL*uL*(SL-uL)
    movsd 0x20(%rsi), %xmm2   # pL
    movsd 0x20(%rdx), %xmm3   # pR
    subsd %xmm3, %xmm2        # pL - pR
    addsd %xmm2, %xmm1        # numerator
    
    movsd (%rdx), %xmm2       # rR
    movsd -0x28(%rbp), %xmm3  # SR
    movsd 0x8(%rdx), %xmm4    # uR
    subsd %xmm4, %xmm3        # SR - uR
    mulsd %xmm3, %xmm2        # rR * (SR - uR)
    
    movsd (%rsi), %xmm3       # rL
    movsd -0x20(%rbp), %xmm4  # SL
    movsd 0x8(%rsi), %xmm5    # uL
    subsd %xmm5, %xmm4        # SL - uL
    mulsd %xmm4, %xmm3        # rL * (SL - uL)
    
    subsd %xmm3, %xmm2        # denominator
    divsd %xmm2, %xmm1        # qs
    movsd %xmm1, -0xe0(%rbp)  # save qs
    
    # Compute nL, dL, nR, dR, ps
    movsd -0x20(%rbp), %xmm0  # SL
    movsd 0x8(%rsi), %xmm1    # uL
    subsd %xmm1, %xmm0        # SL - uL = nL
    movsd %xmm0, -0xe8(%rbp)  # save nL
    
    movsd -0x20(%rbp), %xmm0  # SL
    movsd -0xe0(%rbp), %xmm1  # qs
    subsd %xmm1, %xmm0        # SL - qs = dL
    movsd %xmm0, -0xf0(%rbp)  # save dL
    
    movsd -0x28(%rbp), %xmm0  # SR
    movsd 0x8(%rdx), %xmm1    # uR
    subsd %xmm1, %xmm0        # SR - uR = nR
    movsd %xmm0, -0xf8(%rbp)  # save nR
    
    movsd -0x28(%rbp), %xmm0  # SR
    movsd -0xe0(%rbp), %xmm1  # qs
    subsd %xmm1, %xmm0        # SR - qs = dR
    movsd %xmm0, -0x100(%rbp) # save dR
    
    movsd (%rsi), %xmm0       # rL
    movsd -0xe8(%rbp), %xmm1  # nL
    mulsd %xmm0, %xmm1        # rL * nL
    movsd -0xe0(%rbp), %xmm0  # qs
    movsd 0x8(%rsi), %xmm2    # uL
    subsd %xmm2, %xmm0        # qs - uL
    mulsd %xmm1, %xmm0        # rL * nL * (qs - uL)
    movsd 0x20(%rsi), %xmm1   # pL
    addsd %xmm1, %xmm0        # ps
    movsd %xmm0, -0x108(%rbp) # save ps
    
    # Check qs >= 0
    movsd -0xe0(%rbp), %xmm0  # qs
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    je .L_check_SR
    
    # qs >= 0: use L
    movsd -0x20(%rbp), %xmm0
    movsd %xmm0, -0x110(%rbp) # S = SL
    
    # Compute US
    movsd -0x40(%rbp), %xmm0  # UL[0]
    movsd -0xe8(%rbp), %xmm1  # nL
    mulsd %xmm0, %xmm1        # UL[0] * nL
    movsd -0xf0(%rbp), %xmm0  # dL
    divsd %xmm0, %xmm1        # US[0]
    movsd %xmm1, -0x118(%rbp)
    
    movsd -0x118(%rbp), %xmm0 # US[0]
    movsd -0xe0(%rbp), %xmm1  # qs
    mulsd %xmm0, %xmm1        # US[0] * qs
    movsd %xmm1, -0x120(%rbp) # US[1]
    
    movsd -0x50(%rbp), %xmm0  # UL[2]
    movsd -0xe8(%rbp), %xmm1  # nL
    mulsd %xmm0, %xmm1
    movsd -0xf0(%rbp), %xmm0  # dL
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x128(%rbp) # US[2]
    
    movsd -0x58(%rbp), %xmm0  # UL[3]
    movsd -0xe8(%rbp), %xmm1  # nL
    mulsd %xmm0, %xmm1
    movsd -0xf0(%rbp), %xmm0  # dL
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x130(%rbp) # US[3]
    
    movsd -0x60(%rbp), %xmm0  # UL[4]
    movsd -0xe8(%rbp), %xmm1  # nL
    mulsd %xmm0, %xmm1
    movsd -0xf0(%rbp), %xmm2  # dL
    divsd %xmm2, %xmm1
    
    movsd -0x108(%rbp), %xmm2 # ps
    movsd -0xe0(%rbp), %xmm3  # qs
    mulsd %xmm2, %xmm3        # ps * qs
    movsd 0x20(%rsi), %xmm2   # pL
    movsd 0x8(%rsi), %xmm4    # uL
    mulsd %xmm2, %xmm4        # pL * uL
    subsd %xmm4, %xmm3        # ps*qs - pL*uL
    movsd -0xf0(%rbp), %xmm2  # dL
    divsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, -0x138(%rbp) # US[4]
    
    jmp .L_flux_computation
    
.L_check_SR:
    movsd -0x28(%rbp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    jne .L_use_FR_eos
    
    # SR >= 0: use R
    movsd -0x28(%rbp), %xmm0
    movsd %xmm0, -0x110(%rbp) # S = SR
    
    # Compute US
    movsd -0x68(%rbp), %xmm0  # UR[0]
    movsd -0xf8(%rbp), %xmm1  # nR
    mulsd %xmm0, %xmm1
    movsd -0x100(%rbp), %xmm0 # dR
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x118(%rbp) # US[0]
    
    movsd -0x118(%rbp), %xmm0
    movsd -0xe0(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x120(%rbp) # US[1]
    
    movsd -0x78(%rbp), %xmm0  # UR[2]
    movsd -0xf8(%rbp), %xmm1  # nR
    mulsd %xmm0, %xmm1
    movsd -0x100(%rbp), %xmm0 # dR
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x128(%rbp) # US[2]
    
    movsd -0x80(%rbp), %xmm0  # UR[3]
    movsd -0xf8(%rbp), %xmm1  # nR
    mulsd %xmm0, %xmm1
    movsd -0x100(%rbp), %xmm0 # dR
    divsd %xmm0, %xmm1
    movsd %xmm1, -0x130(%rbp) # US[3]
    
    movsd -0x88(%rbp), %xmm0  # UR[4]
    movsd -0xf8(%rbp), %xmm1  # nR
    mulsd %xmm0, %xmm1
    movsd -0x100(%rbp), %xmm2 # dR
    divsd %xmm2, %xmm1
    
    movsd -0x108(%rbp), %xmm2 # ps
    movsd -0xe0(%rbp), %xmm3  # qs
    mulsd %xmm2, %xmm3
    movsd 0x20(%rdx), %xmm2   # pR
    movsd 0x8(%rdx), %xmm4    # uR
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    movsd -0x100(%rbp), %xmm2 # dR
    divsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, -0x138(%rbp) # US[4]
    
    jmp .L_flux_computation
    
.L_use_FR_eos:
    movsd -0xb8(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd -0xc0(%rbp), %xmm0
    movsd %xmm0, 0x8(%r9)
    movsd -0xc8(%rbp), %xmm0
    movsd %xmm0, 0x10(%r9)
    movsd -0xd0(%rbp), %xmm0
    movsd %xmm0, 0x18(%r9)
    movsd -0xd8(%rbp), %xmm0
    movsd %xmm0, 0x20(%r9)
    jmp .L_next_face
    
.L_flux_computation:
    # F[v] = FF[v] + S * (US[v] - U[v])
    movsd -0x20(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    jne .L_use_FR_flux
    
    # Use FL
    movsd -0x110(%rbp), %xmm0 # S
    movsd -0x118(%rbp), %xmm1 # US[0]
    movsd -0x40(%rbp), %xmm2  # UL[0]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -0x90(%rbp), %xmm2  # FL[0]
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9)
    
    movsd -0x110(%rbp), %xmm0 # S
    movsd -0x120(%rbp), %xmm1 # US[1]
    movsd -0x48(%rbp), %xmm2  # UL[1]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -0x98(%rbp), %xmm2  # FL[1]
    addsd %xmm2, %xmm1
    movsd %xmm1, 0x8(%r9)
    
    movsd -0x110(%rbp), %xmm0 # S
    movsd -0x128(%rbp), %xmm1 # US[2]
    movsd -0x50(%rbp), %xmm2  # UL[2]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -0xa0(%rbp), %xmm2  # FL[2]
    addsd %xmm2, %xmm1
    movsd %xmm1, 0x10(%r9)
    
    movsd -0x110(%rbp), %xmm0 # S
    movsd -0x130(%rbp), %xmm1 # US[3]
    movsd -0x58(%rbp), %xmm2  # UL[3]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -0xa8(%rbp), %xmm2  # FL[3]
    addsd %xmm2, %xmm1
    movsd %xmm1, 0x18(%r9)
    
    movsd -0x110(%rbp), %xmm0 # S
    movsd -0x138(%rbp), %xmm1 # US[4]
    movsd -0x60(%rbp), %xmm2  # UL[4]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -0xb0(%rbp), %xmm2  # FL[4]
    addsd %xmm2, %xmm1
    movsd %xmm1, 0x20(%r9)
    
    jmp .L_next_face
    
.L_use_FR_flux:
    movsd -0x110(%rbp), %xmm0 # S
    movsd -0x118(%rbp), %xmm1 # US[0]
    movsd -0x68(%rbp), %xmm2  # UR[0]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -0xb8(%rbp), %xmm2  # FR[0]
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9)
    
    movsd -0x110(%rbp), %xmm0 # S
    movsd -0x120(%rbp), %xmm1 # US[1]
    movsd -0x70(%rbp), %xmm2  # UR[1]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -0xc0(%rbp), %xmm2  # FR[1]
    addsd %xmm2, %xmm1
    movsd %xmm1, 0x8(%r9)
    
    movsd -0x110(%rbp), %xmm0 # S
    movsd -0x128(%rbp), %xmm1 # US[2]
    movsd -0x78(%rbp), %xmm2  # UR[2]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -0xc8(%rbp), %xmm2  # FR[2]
    addsd %xmm2, %xmm1
    movsd %xmm1, 0x10(%r9)
    
    movsd -0x110(%rbp), %xmm0 # S
    movsd -0x130(%rbp), %xmm1 # US[3]
    movsd -0x80(%rbp), %xmm2  # UR[3]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -0xd0(%rbp), %xmm2  # FR[3]
    addsd %xmm2, %xmm1
    movsd %xmm1, 0x18(%r9)
    
    movsd -0x110(%rbp), %xmm0 # S
    movsd -0x138(%rbp), %xmm1 # US[4]
    movsd -0x88(%rbp), %xmm2  # UR[4]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -0xd8(%rbp), %xmm2  # FR[4]
    addsd %xmm2, %xmm1
    movsd %xmm1, 0x20(%r9)
    
    jmp .L_next_face
    
.L_use_FL:
    movsd -0x90(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd -0x98(%rbp), %xmm0
    movsd %xmm0, 0x8(%r9)
    movsd -0xa0(%rbp), %xmm0
    movsd %xmm0, 0x10(%r9)
    movsd -0xa8(%rbp), %xmm0
    movsd %xmm0, 0x18(%r9)
    movsd -0xb0(%rbp), %xmm0
    movsd %xmm0, 0x20(%r9)
    jmp .L_next_face
    
.L_tiny_values:
    # Set flux to zero
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9)
    movsd %xmm0, 0x8(%r9)
    movsd %xmm0, 0x10(%r9)
    movsd %xmm0, 0x18(%r9)
    movsd %xmm0, 0x20(%r9)
    
.L_next_face:
    add $1, %r10
    jmp .L_face_loop
    
.L_done:
    add $0x1a0, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
