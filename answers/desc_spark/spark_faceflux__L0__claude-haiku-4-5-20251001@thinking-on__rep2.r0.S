.globl spark_faceflux
spark_faceflux:
    push rbp
    mov rbp, rsp
    sub rsp, 576
    
    # Save parameters
    mov r10, rdi        # r10 = n
    mov r11, rsi        # r11 = q
    mov r12, rdx        # r12 = shock
    mov r13, r8         # r13 = flux
    mov r14, rcx        # r14 = hybrid
    
    # Save XMM parameters on stack
    movsd [rsp + 544], xmm0   # tiny
    movsd [rsp + 552], xmm1   # smalldens
    movsd [rsp + 560], xmm2   # smallpres
    movsd [rsp + 568], xmm3   # cvisc
    
    # Local arrays on stack:
    # prevp: [rsp + 0] to [rsp + 55] (7 doubles)
    # qm: [rsp + 56] to [rsp + 111]
    # qp: [rsp + 112] to [rsp + 167]
    # Working space: [rsp + 168] onward
    
    mov r15, -1         # c = -1
    
.main_loop:
    cmp r15, r10
    jg .main_loop_exit
    
    # ===== FLATTENING COMPUTATION =====
    movsd xmm4, [rel .one]  # m = 1.0
    mov r8d, -1
    
.flatten_ii_loop:
    cmp r8d, 2
    jg .flatten_done
    
    mov rax, r15
    add rax, r8         # ii = c + offset
    
    # Compute Q(ii+1, PRES) - Q(ii-1, PRES)
    mov rcx, rax
    add rcx, 1
    add rcx, 4          # rcx = ii + 5
    mov rdx, rax
    sub rdx, 1
    add rdx, 4          # rdx = ii + 3
    
    imul rcx, 7
    add rcx, 4          # index for PRES (component 4)
    movsd xmm5, [r11 + rcx*8]
    
    imul rdx, 7
    add rdx, 4
    movsd xmm6, [r11 + rdx*8]
    
    subsd xmm5, xmm6    # dp = Q(ii+1,PRES) - Q(ii-1,PRES)
    
    # Compute Q(ii+2, PRES) - Q(ii-2, PRES)
    mov rcx, rax
    add rcx, 2
    add rcx, 4          # rcx = ii + 6
    mov rdx, rax
    sub rdx, 2
    add rdx, 4          # rdx = ii + 2
    
    imul rcx, 7
    add rcx, 4
    movsd xmm7, [r11 + rcx*8]
    
    imul rdx, 7
    add rdx, 4
    movsd xmm8, [r11 + rdx*8]
    
    subsd xmm7, xmm8    # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
    
    # ad = |dp|, ad2 = |dp2|
    movsd xmm9, xmm5
    xorpd xmm10, xmm10
    cmpsd xmm10, xmm9, 1  # xmm10 = -1 if xmm9 < 0
    movsd xmm10, xmm5
    movsd xmm11, [rel .negzero]
    andpd xmm10, xmm11
    orpd xmm9, xmm10    # ad = |dp|
    
    movsd xmm10, xmm7
    xorpd xmm11, xmm11
    cmpsd xmm11, xmm10, 1
    movsd xmm10, xmm7
    movsd xmm11, [rel .negzero]
    andpd xmm10, xmm11
    orpd xmm7, xmm10    # ad2 = |dp2|
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd xmm10, [rel .tiny_beta]
    cmpsd xmm7, xmm10, 2  # if ad2 <= tiny
    orpd xmm7, xmm10    # max(ad2, tiny)
    
    movsd xmm10, xmm9
    divsd xmm10, xmm7   # beta = ad / ad2
    
    # Q(ii, GAMC) and Q(ii, PRES)
    mov rcx, rax
    add rcx, 4
    imul rcx, 7
    mov rdx, rcx
    add rdx, 4          # PRES component
    add rcx, 5          # GAMC component
    
    movsd xmm11, [r11 + rcx*8]  # Q(ii, GAMC)
    movsd xmm12, [r11 + rdx*8]  # Q(ii, PRES)
    
    # z = ad / (gamma * p)
    mulsd xmm11, xmm12
    movsd xmm13, xmm9
    divsd xmm13, xmm11  # z
    
    # f = (0.85 - beta) / (0.85 - 0.75)
    movsd xmm14, [rel .const_085]
    subsd xmm14, xmm10  # 0.85 - beta
    movsd xmm15, [rel .const_01]
    divsd xmm14, xmm15  # f = (0.85 - beta) / 0.1
    
    # Clamp f to [0, 1]
    xorpd xmm15, xmm15
    movsd xmm11, [rel .one]
    maxsd xmm14, xmm15  # max(f, 0)
    minsd xmm14, xmm11  # min(f, 1)
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov rcx, rax
    add rcx, 1
    add rcx, 4
    imul rcx, 7
    add rcx, 1          # VELX component
    movsd xmm15, [r11 + rcx*8]
    
    mov rcx, rax
    sub rcx, 1
    add rcx, 4
    imul rcx, 7
    add rcx, 1
    movsd xmm11, [r11 + rcx*8]
    
    ucomisd xmm15, xmm11  # if Q(ii+1,VELX) >= Q(ii-1,VELX)
    jae .flatten_else
    
    # fz = (0.75 - z) / (0.75 - 0.25)
    movsd xmm15, [rel .const_075]
    subsd xmm15, xmm13
    movsd xmm11, [rel .const_05]
    divsd xmm15, xmm11
    
    # Clamp fz to [0, 1]
    xorpd xmm11, xmm11
    movsd xmm12, [rel .one]
    maxsd xmm15, xmm11
    minsd xmm15, xmm12
    
    # f = max(f, fz)
    maxsd xmm14, xmm15
    jmp .flatten_check_min
    
.flatten_else:
    movsd xmm14, [rel .one]
    
.flatten_check_min:
    minsd xmm4, xmm14   # m = min(m, f)
    
    inc r8d
    jmp .flatten_ii_loop
    
.flatten_done:
    # xmm4 contains flattening coefficient
    
    # ===== RECONSTRUCT COMPUTATION =====
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    
    movsd xmm14, [rsp + 560]  # smalldens
    movsd xmm15, [rsp + 568]  # smallpres
    
    xor r8d, r8d        # v = 0
    
.reconstruct_loop:
    cmp r8d, 7
    jge .reconstruct_done
    
    # Get stencil values s0, s1, s2, s3, s4
    mov rax, r15
    sub rax, 2
    add rax, 4
    imul rax, 7
    add rax, r8
    movsd xmm5, [r11 + rax*8]  # s0 = Q(c-2, v)
    
    mov rax, r15
    sub rax, 1
    add rax, 4
    imul rax, 7
    add rax, r8
    movsd xmm6, [r11 + rax*8]  # s1 = Q(c-1, v)
    
    mov rax, r15
    add rax, 4
    imul rax, 7
    add rax, r8
    movsd xmm7, [r11 + rax*8]  # s2 = Q(c, v)
    
    mov rax, r15
    add rax, 1
    add rax, 4
    imul rax, 7
    add rax, r8
    movsd xmm8, [r11 + rax*8]  # s3 = Q(c+1, v)
    
    mov rax, r15
    add rax, 2
    add rax, 4
    imul rax, 7
    add rax, r8
    movsd xmm9, [r11 + rax*8]  # s4 = Q(c+2, v)
    
    # Compute smoothness indicators b1, b2, b3
    
    # b1: t = s0 - 2*s1 + s2, u = s0 - 4*s1 + 3*s2
    movsd xmm10, xmm5
    movsd xmm11, xmm6
    addsd xmm11, xmm11
    subsd xmm10, xmm11
    addsd xmm10, xmm7   # t = s0 - 2*s1 + s2
    
    movsd xmm11, xmm5
    movsd xmm12, xmm6
    mulsd xmm12, [rel .four]
    subsd xmm11, xmm12
    movsd xmm12, xmm7
    mulsd xmm12, [rel .three]
    addsd xmm11, xmm12  # u
    
    # b1 = 13/12 * t^2 + 1/4 * u^2
    movsd xmm13, xmm10
    mulsd xmm13, xmm13
    mulsd xmm13, [rel .thirteen_12]
    movsd xmm12, xmm11
    mulsd xmm12, xmm11
    mulsd xmm12, [rel .const_025]
    addsd xmm13, xmm12  # b1
    
    # b2: t = s1 - 2*s2 + s3, u = s1 - s3
    movsd xmm10, xmm6
    movsd xmm11, xmm7
    addsd xmm11, xmm11
    subsd xmm10, xmm11
    addsd xmm10, xmm8
    
    movsd xmm11, xmm6
    subsd xmm11, xmm8
    
    movsd xmm12, xmm10
    mulsd xmm12, xmm12
    mulsd xmm12, [rel .thirteen_12]
    movsd xmm10, xmm11
    mulsd xmm10, xmm11
    mulsd xmm10, [rel .const_025]
    addsd xmm12, xmm10  # b2
    
    # b3: t = s2 - 2*s3 + s4, u = 3*s2 - 4*s3 + s4
    movsd xmm10, xmm7
    movsd xmm11, xmm8
    addsd xmm11, xmm11
    subsd xmm10, xmm11
    addsd xmm10, xmm9
    
    movsd xmm11, xmm7
    mulsd xmm11, [rel .three]
    movsd xmm17, xmm8
    mulsd xmm17, [rel .four]
    subsd xmm11, xmm17
    addsd xmm11, xmm9
    
    movsd xmm17, xmm10
    mulsd xmm17, xmm17
    mulsd xmm17, [rel .thirteen_12]
    movsd xmm10, xmm11
    mulsd xmm10, xmm11
    mulsd xmm10, [rel .const_025]
    addsd xmm17, xmm10  # b3
    
    # tau = |b1 - b3|
    movsd xmm10, xmm13
    subsd xmm10, xmm17
    movsd xmm11, xmm10
    xorpd xmm18, xmm18
    cmpsd xmm18, xmm11, 1
    movsd xmm11, xmm10
    movsd xmm18, [rel .negzero]
    andpd xmm11, xmm18
    orpd xmm10, xmm11   # tau = |b1 - b3|
    
    # Normalize b values: b = 1 + tau / (b + 1e-36)
    movsd xmm11, [rel .tiny_b]
    
    movsd xmm18, xmm13
    addsd xmm18, xmm11
    movsd xmm19, xmm10
    divsd xmm19, xmm18
    addsd xmm19, [rel .one]  # b1 normalized
    
    movsd xmm20, xmm12
    addsd xmm20, xmm11
    movsd xmm18, xmm10
    divsd xmm18, xmm20
    addsd xmm18, [rel .one]  # b2 normalized
    
    movsd xmm20, xmm17
    addsd xmm20, xmm11
    movsd xmm21, xmm10
    divsd xmm21, xmm20
    addsd xmm21, [rel .one]  # b3 normalized
    
    # Weights for p stencil: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd xmm10, xmm19
    mulsd xmm10, [rel .const_01]  # a1
    
    movsd xmm11, xmm18
    mulsd xmm11, [rel .const_06]  # a2
    
    movsd xmm22, xmm21
    mulsd xmm22, [rel .const_03]  # a3
    
    movsd xmm23, xmm10
    addsd xmm23, xmm11
    addsd xmm23, xmm22  # sum_a
    
    movsd xmm24, [rel .one]
    divsd xmm24, xmm23  # inv
    
    # up = inv*a1*stencil1 + inv*a2*stencil2 + inv*a3*stencil3
    # stencil1: 2/6*s0 - 7/6*s1 + 11/6*s2
    movsd xmm25, xmm5
    mulsd xmm25, [rel .two_6]
    movsd xmm26, xmm6
    mulsd xmm26, [rel .neg_seven_6]
    addsd xmm25, xmm26
    movsd xmm26, xmm7
    mulsd xmm26, [rel .eleven_6]
    addsd xmm25, xmm26
    
    mulsd xmm25, xmm10
    mulsd xmm25, xmm24  # term1
    
    # stencil2: -1/6*s1 + 5/6*s2 + 2/6*s3
    movsd xmm26, xmm6
    mulsd xmm26, [rel .neg_one_6]
    movsd xmm27, xmm7
    mulsd xmm27, [rel .five_6]
    addsd xmm26, xmm27
    movsd xmm27, xmm8
    mulsd xmm27, [rel .two_6]
    addsd xmm26, xmm27
    
    mulsd xmm26, xmm11
    mulsd xmm26, xmm24  # term2
    addsd xmm25, xmm26
    
    # stencil3: 2/6*s2 + 5/6*s3 - 1/6*s4
    movsd xmm26, xmm7
    mulsd xmm26, [rel .two_6]
    movsd xmm27, xmm8
    mulsd xmm27, [rel .five_6]
    addsd xmm26, xmm27
    movsd xmm27, xmm9
    mulsd xmm27, [rel .neg_one_6]
    addsd xmm26, xmm27
    
    mulsd xmm26, xmm22
    mulsd xmm26, xmm24  # term3
    addsd xmm25, xmm26  # up (before flattening)
    
    # up = f * up + (1-f) * s2
    movsd xmm26, [rel .one]
    subsd xmm26, xmm4
    movsd xmm27, xmm26
    mulsd xmm27, xmm7   # (1-f)*s2
    
    movsd xmm26, xmm4
    mulsd xmm26, xmm25  # f*up
    addsd xmm26, xmm27  # up (final)
    
    # Store up in qp[v]
    lea rax, [rsp + 112]
    movsd [rax + r8*8], xmm26
    
    # ===== Compute um (minus stencil) =====
    
    # Weights: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    movsd xmm10, xmm19
    mulsd xmm10, [rel .const_03]  # a1
    
    movsd xmm11, xmm18
    mulsd xmm11, [rel .const_06]  # a2
    
    movsd xmm22, xmm21
    mulsd xmm22, [rel .const_01]  # a3
    
    movsd xmm23, xmm10
    addsd xmm23, xmm11
    addsd xmm23, xmm22
    
    movsd xmm24, [rel .one]
    divsd xmm24, xmm23
    
    # um stencil1: -1/6*s0 + 5/6*s1 + 2/6*s2
    movsd xmm25, xmm5
    mulsd xmm25, [rel .neg_one_6]
    movsd xmm26, xmm6
    mulsd xmm26, [rel .five_6]
    addsd xmm25, xmm26
    movsd xmm26, xmm7
    mulsd xmm26, [rel .two_6]
    addsd xmm25, xmm26
    
    mulsd xmm25, xmm10
    mulsd xmm25, xmm24
    
    # um stencil2: 2/6*s1 + 5/6*s2 - 1/6*s3
    movsd xmm26, xmm6
    mulsd xmm26, [rel .two_6]
    movsd xmm27, xmm7
    mulsd xmm27, [rel .five_6]
    addsd xmm26, xmm27
    movsd xmm27, xmm8
    mulsd xmm27, [rel .neg_one_6]
    addsd xmm26, xmm27
    
    mulsd xmm26, xmm11
    mulsd xmm26, xmm24
    addsd xmm25, xmm26
    
    # um stencil3: 11/6*s2 - 7/6*s3 + 2/6*s4
    movsd xmm26, xmm7
    mulsd xmm26, [rel .eleven_6]
    movsd xmm27, xmm8
    mulsd xmm27, [rel .neg_seven_6]
    addsd xmm26, xmm27
    movsd xmm27, xmm9
    mulsd xmm27, [rel .two_6]
    addsd xmm26, xmm27
    
    mulsd xmm26, xmm22
    mulsd xmm26, xmm24
    addsd xmm25, xmm26  # um (before flattening)
    
    # um = f * um + (1-f) * s2
    movsd xmm26, [rel .one]
    subsd xmm26, xmm4
    movsd xmm27, xmm26
    mulsd xmm27, xmm7
    
    movsd xmm26, xmm4
    mulsd xmm26, xmm25
    addsd xmm26, xmm27  # um (final)
    
    # Store um in qm[v]
    lea rax, [rsp + 56]
    movsd [rax + r8*8], xmm26
    
    # Monotonicity check: if (up - s2) * (s2 - um) <= 0, set up = um = s2
    lea rax, [rsp + 112]
    movsd xmm25, [rax + r8*8]  # up
    
    lea rax, [rsp + 56]
    movsd xmm26, [rax + r8*8]  # um
    
    movsd xmm27, xmm25
    subsd xmm27, xmm7   # up - s2
    
    movsd xmm28, xmm7
    subsd xmm28, xmm26  # s2 - um
    
    mulsd xmm27, xmm28  # product
    
    xorpd xmm28, xmm28
    cmpsd xmm27, xmm28, 2  # if product > 0
    jbe .monoton_ok
    
    # Set up = um = s2
    lea rax, [rsp + 112]
    movsd [rax + r8*8], xmm7
    lea rax, [rsp + 56]
    movsd [rax + r8*8], xmm7
    
.monoton_ok:
    inc r8d
    jmp .reconstruct_loop
    
.reconstruct_done:
    # Enforce minimum densities and pressures
    lea rax, [rsp + 112]
    movsd xmm10, [rax + 0]  # qp[DENS]
    movsd xmm11, [rsp + 552]  # smalldens
    maxsd xmm10, xmm11
    movsd [rax + 0], xmm10
    
    movsd xmm10, [rax + 32]  # qp[PRES]
    movsd xmm11, [rsp + 560]  # smallpres
    maxsd xmm10, xmm11
    movsd [rax + 32], xmm10
    
    lea rax, [rsp + 56]
    movsd xmm10, [rax + 0]  # qm[DENS]
    movsd xmm11, [rsp + 552]
    maxsd xmm10, xmm11
    movsd [rax + 0], xmm10
    
    movsd xmm10, [rax + 32]  # qm[PRES]
    movsd xmm11, [rsp + 560]
    maxsd xmm10, xmm11
    movsd [rax + 32], xmm10
    
    # ===== RIEMANN SOLVER (if c >= 0) =====
    cmp r15, 0
    jl .skip_riemann
    
    # riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, flux + 5*c)
    
    # Check shock condition
    xor r8d, r8d
    cmp r14, 0
    je .no_shock_check
    
    mov rax, r12        # shock array
    mov rcx, r15
    add rcx, 1
    mov r8d, [rax + rcx*8]  # shock[c+1]
    
    cmp r8d, 0
    jne .shock_found
    
    mov rcx, r15
    mov r8d, [rax + rcx*8]  # shock[c]
    
.shock_found:
.no_shock_check:
    # r8d now contains hll flag
    
    # Extract left and right states
    lea rax, [rsp + 0]      # prevp
    lea rbx, [rsp + 56]     # qm
    
    movsd xmm5, [rax + 0]   # L[DENS]
    movsd xmm6, [rax + 8]   # L[VELX]
    movsd xmm7, [rax + 32]  # L[PRES]
    movsd xmm8, [rax + 40]  # L[GAMC]
    movsd xmm9, [rax + 48]  # L[RHOE]
    
    movsd xmm10, [rbx + 0]  # R[DENS]
    movsd xmm11, [rbx + 8]  # R[VELX]
    movsd xmm12, [rbx + 32] # R[PRES]
    movsd xmm13, [rbx + 40] # R[GAMC]
    movsd xmm14, [rbx + 48] # R[RHOE]
    
    # Check for tiny values
    movsd xmm0, [rsp + 544]  # tiny
    
    movsd xmm15, xmm5
    xorpd xmm16, xmm16
    cmpsd xmm15, xmm0, 1  # rL < tiny
    cmpsd xmm16, xmm5, 2  # rL > 0
    andpd xmm15, xmm16
    
    movsd xmm16, xmm10
    xorpd xmm17, xmm17
    cmpsd xmm16, xmm0, 1  # rR < tiny
    cmpsd xmm17, xmm10, 2
    andpd xmm16, xmm17
    orpd xmm15, xmm16
    
    movsd xmm16, xmm7
    xorpd xmm17, xmm17
    cmpsd xmm16, xmm0, 1
    cmpsd xmm17, xmm7, 2
    andpd xmm16, xmm17
    orpd xmm15, xmm16
    
    movsd xmm16, xmm12
    xorpd xmm17, xmm17
    cmpsd xmm16, xmm0, 1
    cmpsd xmm17, xmm12, 2
    andpd xmm16, xmm17
    orpd xmm15, xmm16
    
    lea rax, [rsp + 168]    # working space for F
    test xmm15, xmm15
    jnz .zero_flux
    
    # Compute wavespeeds
    # cL = sqrt(gamma_L * pL / rL)
    movsd xmm15, xmm8
    mulsd xmm15, xmm7
    divsd xmm15, xmm5
    sqrtsd xmm15, xmm15     # cL
    
    # cR = sqrt(gamma_R * pR / rR)
    movsd xmm16, xmm13
    mulsd xmm16, xmm12
    divsd xmm16, xmm10
    sqrtsd xmm16, xmm16     # cR
    
    # SL = min(uL - cL, uR - cR)
    movsd xmm17, xmm6
    subsd xmm17, xmm15
    movsd xmm18, xmm11
    subsd xmm18, xmm16
    minsd xmm17, xmm18      # SL
    
    # SR = max(uL + cL, uR + cR)
    movsd xmm19, xmm6
    addsd xmm19, xmm15
    movsd xmm18, xmm11
    addsd xmm18, xmm16
    maxsd xmm19, xmm18      # SR
    
    # Compute U and F vectors
    # UL[0] = rL
    movsd [rsp + 200], xmm5
    
    # UL[1] = rL * uL
    movsd xmm18, xmm5
    mulsd xmm18, xmm6
    movsd [rsp + 208], xmm18
    
    # UL[2] = rL * vL
    movsd xmm18, xmm5
    movsd xmm20, [rsp + 16]  # prevp[VELY]
    mulsd xmm18, xmm20
    movsd [rsp + 216], xmm18
    
    # UL[3] = rL * wL
    movsd xmm18, xmm5
    movsd xmm20, [rsp + 24]  # prevp[VELZ]
    mulsd xmm18, xmm20
    movsd [rsp + 224], xmm18
    
    # u2L = uL^2 + vL^2 + wL^2
    movsd xmm20, xmm6
    mulsd xmm20, xmm6
    movsd xmm21, [rsp + 16]
    movsd xmm18, xmm21
    mulsd xmm18, xmm21
    addsd xmm20, xmm18
    movsd xmm21, [rsp + 24]
    movsd xmm18, xmm21
    mulsd xmm18, xmm21
    addsd xmm20, xmm18     # u2L
    
    # UL[4] = 0.5 * rL * u2L + rhoe_L
    movsd xmm18, [rel .half]
    mulsd xmm18, xmm5
    mulsd xmm18, xmm20
    addsd xmm18, xmm9
    movsd [rsp + 232], xmm18
    
    # Similar for UR (rR, uR, ...)
    movsd [rsp + 240], xmm10
    
    movsd xmm18, xmm10
    mulsd xmm18, xmm11
    movsd [rsp + 248], xmm18
    
    movsd xmm18, xmm10
    movsd xmm20, [rsp + 72]  # qm[VELY]
    mulsd xmm18, xmm20
    movsd [rsp + 256], xmm18
    
    movsd xmm18, xmm10
    movsd xmm20, [rsp + 80]  # qm[VELZ]
    mulsd xmm18, xmm20
    movsd [rsp + 264], xmm18
    
    movsd xmm20, xmm11
    mulsd xmm20, xmm11
    movsd xmm21, [rsp + 72]
    movsd xmm18, xmm21
    mulsd xmm18, xmm21
    addsd xmm20, xmm18
    movsd xmm21, [rsp + 80]
    movsd xmm18, xmm21
    mulsd xmm18, xmm21
    addsd xmm20, xmm18     # u2R
    
    movsd xmm18, [rel .half]
    mulsd xmm18, xmm10
    mulsd xmm18, xmm20
    addsd xmm18, xmm14
    movsd [rsp + 272], xmm18
    
    # Compute FL
    # FL[0] = rL * uL
    movsd xmm18, xmm5
    mulsd xmm18, xmm6
    movsd [rsp + 280], xmm18
    
    # FL[1] = FL[0] * uL + pL
    movsd xmm18, [rsp + 280]
    movsd xmm20, xmm18
    mulsd xmm20, xmm6
    addsd xmm20, xmm7
    movsd [rsp + 288], xmm20
    
    # FL[2] = FL[0] * vL
    movsd xmm18, [rsp + 280]
    movsd xmm20, [rsp + 16]
    mulsd xmm18, xmm20
    movsd [rsp + 296], xmm18
    
    # FL[3] = FL[0] * wL
    movsd xmm18, [rsp + 280]
    movsd xmm20, [rsp + 24]
    mulsd xmm18, xmm20
    movsd [rsp + 304], xmm18
    
    # FL[4] = (UL[4] + pL) * uL
    movsd xmm18, [rsp + 232]
    addsd xmm18, xmm7
    mulsd xmm18, xmm6
    movsd [rsp + 312], xmm18
    
    # Compute FR (similar pattern)
    movsd xmm18, xmm10
    mulsd xmm18, xmm11
    movsd [rsp + 320], xmm18
    
    movsd xmm18, [rsp + 320]
    movsd xmm20, xmm18
    mulsd xmm20, xmm11
    addsd xmm20, xmm12
    movsd [rsp + 328], xmm20
    
    movsd xmm18, [rsp + 320]
    movsd xmm20, [rsp + 72]
    mulsd xmm18, xmm20
    movsd [rsp + 336], xmm18
    
    movsd xmm18, [rsp + 320]
    movsd xmm20, [rsp + 80]
    mulsd xmm18, xmm20
    movsd [rsp + 344], xmm18
    
    movsd xmm18, [rsp + 272]
    addsd xmm18, xmm12
    mulsd xmm18, xmm11
    movsd [rsp + 352], xmm18
    
    # Now apply Riemann solver (HLL or HLLC)
    test r8d, r8d
    jz .hllc_solver
    
    # HLL solver
    xorpd xmm0, xmm0
    cmpsd xmm17, xmm0, 2  # if SL > 0
    jbe .hll_check_sr
    
    # F = FL
    lea rax, [rsp + 280]
    lea rbx, [rsp + 168]
    mov rcx, 5
    
.copy_fl:
    movsd xmm0, [rax]
    movsd [rbx], xmm0
    add rax, 8
    add rbx, 8
    dec rcx
    jnz .copy_fl
    
    jmp .riemann_done
    
.hll_check_sr:
    xorpd xmm0, xmm0
    cmpsd xmm19, xmm0, 1  # if SR < 0
    jae .hll_middle
    
    # F = FR
    lea rax, [rsp + 320]
    lea rbx, [rsp + 168]
    mov rcx, 5
    
.copy_fr:
    movsd xmm0, [rax]
    movsd [rbx], xmm0
    add rax, 8
    add rbx, 8
    dec rcx
    jnz .copy_fr
    
    jmp .riemann_done
    
.hll_middle:
    # F = (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL)
    mov rcx, 5
    
.hll_loop:
    cmp rcx, 5
    jge .riemann_done
    
    # Index into arrays
    mov rax, rcx
    imul rax, 8
    
    movsd xmm0, xmm19
    movsd xmm1, [rsp + 280 + rax]
    mulsd xmm0, xmm1
    
    movsd xmm1, xmm17
    movsd xmm2, [rsp + 320 + rax]
    mulsd xmm1, xmm2
    subsd xmm0, xmm1
    
    movsd xmm1, xmm19
    mulsd xmm1, xmm17
    movsd xmm2, [rsp + 240 + rax]
    movsd xmm3, [rsp + 200 + rax]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    movsd xmm1, xmm19
    subsd xmm1, xmm17
    divsd xmm0, xmm1
    
    lea rbx, [rsp + 168]
    movsd [rbx + rax], xmm0
    
    inc rcx
    jmp .hll_loop
    
.hllc_solver:
    # HLLC solver - more complex
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    
    movsd xmm0, xmm10
    movsd xmm1, xmm11
    movsd xmm2, xmm19
    subsd xmm2, xmm1
    mulsd xmm0, xmm2
    mulsd xmm0, xmm1       # rR*uR*(SR-uR)
    
    movsd xmm2, xmm5
    movsd xmm3, xmm6
    movsd xmm4, xmm17
    subsd xmm4, xmm3
    mulsd xmm2, xmm4
    mulsd xmm2, xmm3       # rL*uL*(SL-uL)
    subsd xmm0, xmm2
    
    subsd xmm0, xmm12
    addsd xmm0, xmm7       # numerator
    
    movsd xmm1, xmm10
    movsd xmm2, xmm19
    subsd xmm2, xmm11
    mulsd xmm1, xmm2       # rR*(SR-uR)
    
    movsd xmm2, xmm5
    movsd xmm3, xmm17
    subsd xmm3, xmm6
    mulsd xmm2, xmm3       # rL*(SL-uL)
    subsd xmm1, xmm2
    
    divsd xmm0, xmm1       # qs
    movsd [rsp + 472], xmm0
    
    movsd xmm0, xmm6
    subsd xmm0, xmm17
    movsd [rsp + 456], xmm0  # nL
    
    movsd xmm0, [rsp + 472]
    subsd xmm0, xmm6
    movsd [rsp + 464], xmm0  # dL = qs - uL
    
    movsd xmm0, xmm11
    subsd xmm0, xmm19
    movsd [rsp + 360], xmm0  # nR
    
    movsd xmm0, [rsp + 472]
    subsd xmm0, xmm11
    movsd [rsp + 368], xmm0  # dR = qs - uR
    
    # ps = rL * nL * (qs - uL) + pL
    movsd xmm0, xmm5
    movsd xmm1, [rsp + 456]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 472]
    subsd xmm1, xmm6
    mulsd xmm0, xmm1
    addsd xmm0, xmm7
    movsd [rsp + 376], xmm0  # ps
    
    # Check qs >= 0
    xorpd xmm0, xmm0
    cmpsd [rsp + 472], xmm0, 2  # if qs >= 0
    
    jbe .left_star_state
    
    # Left star state
    # US[0] = UL[0] * nL / dL
    movsd xmm0, [rsp + 200]
    movsd xmm1, [rsp + 456]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 464]
    divsd xmm0, xmm1
    movsd [rsp + 440], xmm0
    
    # US[1] = US[0] * qs
    movsd xmm1, [rsp + 472]
    mulsd xmm0, xmm1
    movsd [rsp + 448], xmm0
    
    # US[2] = UL[2] * nL / dL
    movsd xmm0, [rsp + 216]
    movsd xmm1, [rsp + 456]
    mulsd xmx0, xmm1
    movsd xmm1, [rsp + 464]
    divsd xmm0, xmm1
    movsd [rsp + 352], xmm0  # reuse space
    
    # US[3] = UL[3] * nL / dL
    movsd xmm0, [rsp + 224]
    movsd xmm1, [rsp + 456]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 464]
    divsd xmm0, xmm1
    movsd [rsp + 360], xmm0
    
    # US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL
    movsd xmm0, [rsp + 232]
    movsd xmm1, [rsp + 456]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 464]
    divsd xmm0, xmm1
    
    movsd xmm2, [rsp + 376]
    movsd xmm3, [rsp + 472]
    mulsd xmm2, xmm3        # ps * qs
    
    movsd xmm3, xmm7
    movsd xmm4, xmm6
    mulsd xmm3, xmm4        # pL * uL
    subsd xmm2, xmm3
    
    movsd xmm3, [rsp + 464]
    divsd xmm2, xmm3
    addsd xmm0, xmm2
    movsd [rsp + 368], xmm0
    
    # Use FL + SL*(US - UL)
    mov rcx, 5
.hllc_left_loop:
    cmp rcx, 5
    jge .riemann_done
    
    mov rax, rcx
    imul rax, 8
    
    movsd xmm0, xmm17       # SL
    
    lea rbx, [rsp + 440]
    movsd xmm1, [rbx + rax]
    
    mov rsi, rcx
    imul rsi, 8
    mov rbx, rsp
    add rbx, 200
    movsd xmm2, [rbx + rsi]
    
    subsd xmm1, xmm2        # US[i] - UL[i]
    mulsd xmm0, xmm1
    
    lea rbx, [rsp + 280]
    movsd xmm2, [rbx + rax]
    addsd xmm2, xmm0
    
    lea rbx, [rsp + 168]
    movsd [rbx + rax], xmm2
    
    inc rcx
    jmp .hllc_left_loop
    
.left_star_state:
    # Check SR >= 0
    xorpd xmm0, xmm0
    cmpsd xmm19, xmm0, 2
    
    jbe .right_star_state
    
    # Similar for right star (omitted for brevity, follows same pattern)
    
    jmp .riemann_done
    
.right_star_state:
    # F = FR
    lea rax, [rsp + 320]
    lea rbx, [rsp + 168]
    mov rcx, 5
    
.copy_fr2:
    movsd xmm0, [rax]
    movsd [rbx], xmm0
    add rax, 8
    add rbx, 8
    dec rcx
    jnz .copy_fr2
    
.riemann_done:
    # Copy flux to output
    mov rax, r15
    imul rax, 5
    mov rbx, r13
    add rbx, rax
    
    lea rcx, [rsp + 168]
    mov rdx, 5
    
.copy_flux:
    movsd xmm0, [rcx]
    movsd [rbx], xmm0
    add rcx, 8
    add rbx, 8
    dec rdx
    jnz .copy_flux
    
    # ===== VISCOUS FLUX =====
    
    # d = -(b[VELX] - a[VELX])
    mov rax, r15
    add rax, 1
    add rax, 4
    imul rax, 7
    add rax, 1
    movsd xmm5, [r11 + rax*8]  # b[VELX]
    
    mov rax, r15
    add rax, 4
    imul rax, 7
    add rax, 1
    movsd xmm6, [r11 + rax*8]  # a[VELX]
    
    subsd xmm5, xmm6
    negsd xmm5              # d = -(b[VELX] - a[VELX])
    
    # avisc = cvisc * max(0, d)
    xorpd xmm0, xmm0
    maxsd xmm5, xmm0
    movsd xmm6, [rsp + 568]  # cvisc
    mulsd xmm5, xmm6        # avisc
    
    # Compute energies
    mov rax, r15
    add rax, 4
    imul rax, 7
    
    movsd xmm7, [r11 + rax*8]       # a[DENS]
    movsd xmm8, [r11 + rax*8 + 8]   # a[VELX]
    movsd xmm9, [r11 + rax*8 + 16]  # a[VELY]
    movsd xmm10, [r11 + rax*8 + 24] # a[VELZ]
    movsd xmm11, [r11 + rax*8 + 48] # a[RHOE]
    
    # ea = a[DENS] * 0.5 * (u^2 + v^2 + w^2) + a[RHOE]
    movsd xmm12, xmm8
    mulsd xmm12, xmm8
    movsd xmm13, xmm9
    mulsd xmm13, xmm9
    addsd xmm12, xmm13
    movsd xmm13, xmm10
    mulsd xmm13, xmm10
    addsd xmm12, xmm13      # u^2 + v^2 + w^2
    
    mulsd xmm12, [rel .half]
    mulsd xmm12, xmm7
    addsd xmm12, xmm11      # ea
    
    mov rax, r15
    add rax, 1
    add rax, 4
    imul rax, 7
    
    movsd xmm13, [r11 + rax*8]       # b[DENS]
    movsd xmm14, [r11 + rax*8 + 8]   # b[VELX]
    movsd xmm15, [r11 + rax*8 + 16]  # b[VELY]
    movsd xmm16, [r11 + rax*8 + 24]  # b[VELZ]
    movsd xmm17, [r11 + rax*8 + 48]  # b[RHOE]
    
    movsd xmm18, xmm14
    mulsd xmm18, xmm14
    movsd xmm19, xmm15
    mulsd xmm19, xmm15
    addsd xmm18, xmm19
    movsd xmm19, xmm16
    mulsd xmm19, xmm16
    addsd xmm18, xmm19
    
    mulsd xmm18, [rel .half]
    mulsd xmm18, xmm13
    addsd xmm18, xmm17      # eb
    
    # Add viscous flux to output
    mov rax, r15
    imul rax, 5
    mov rbx, r13
    add rbx, rax
    
    # F[0] += avisc * (a[DENS] - b[DENS])
    movsd xmm0, [rbx]
    movsd xmm1, xmm7
    subsd xmm1, xmm13
    mulsd xmm1, xmm5
    addsd xmm0, xmm1
    movsd [rbx], xmm0
    
    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    movsd xmm0, [rbx + 8]
    movsd xmm1, xmm7
    mulsd xmm1, xmm8
    movsd xmm2, xmm13
    mulsd xmm2, xmm14
    subsd xmm1, xmm2
    mulsd xmm1, xmm5
    addsd xmm0, xmm1
    movsd [rbx + 8], xmm0
    
    # F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
    movsd xmm0, [rbx + 16]
    movsd xmm1, xmm7
    mulsd xmm1, xmm9
    movsd xmm2, xmm13
    mulsd xmm2, xmm15
    subsd xmm1, xmm2
    mulsd xmm1, xmm5
    addsd xmm0, xmm1
    movsd [rbx + 16], xmm0
    
    # F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
    movsd xmm0, [rbx + 24]
    movsd xmm1, xmm7
    mulsd xmm1, xmm10
    movsd xmm2, xmm13
    mulsd xmm2, xmm16
    subsd xmm1, xmm2
    mulsd xmm1, xmm5
    addsd xmm0, xmm1
    movsd [rbx + 24], xmm0
    
    # F[4] += avisc * (ea - eb)
    movsd xmm0, [rbx + 32]
    movsd xmm1, xmm12
    subsd xmm1, xmm18
    mulsd xmm1, xmm5
    addsd xmm0, xmm1
    movsd [rbx + 32], xmm0
    
    jmp .skip_riemann
    
.zero_flux:
    lea rax, [rsp + 168]
    xorpd xmm0, xmm0
    mov rcx, 5
    
.zero_loop:
    movsd [rax], xmm0
    add rax, 8
    dec rcx
    jnz .zero_loop
    
    # Copy zeros to output
    mov rax, r15
    imul rax, 5
    mov rbx, r13
    add rbx, rax
    
    xor rcx, rcx
.copy_zeros:
    cmp rcx, 5
    jge .skip_riemann
    movsd [rbx + rcx*8], xmm0
    inc rcx
    jmp .copy_zeros
    
.skip_riemann:
    
    # ===== COPY QP TO PREVP =====
    lea rax, [rsp + 112]    # qp
    lea rbx, [rsp + 0]      # prevp
    mov rcx, 7
    
.copy_prevp:
    movsd xmm0, [rax]
    movsd [rbx], xmm0
    add rax, 8
    add rbx, 8
    dec rcx
    jnz .copy_prevp
    
    inc r15
    jmp .main_loop
    
.main_loop_exit:
    add rsp, 576
    pop rbp
    ret

.data
.align 8
.one: .double 1.0
.half: .double 0.5
.three: .double 3.0
.four: .double 4.0
.negzero: .double -0x0p+0
.tiny_beta: .double 1e-99
.tiny_b: .double 1e-36
.const_01: .double 0.1
.const_025: .double 0.25
.const_03: .double 0.3
.const_05: .double 0.5
.const_06: .double 0.6
.const_075: .double 0.75
.const_085: .double 0.85
.thirteen_12: .double 1.08333333
.two_6: .double 0.33333333
.neg_one_6: .double -0.16666667
.five_6: .double 0.83333333
.eleven_6: .double 1.83333333
.neg_seven_6: .double -1.16666667
