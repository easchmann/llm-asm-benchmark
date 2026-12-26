.globl spark_riemann
.text
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $176, %rsp

    # Arguments (System V calling convention):
    # rdi: n
    # rsi: qm
    # rdx: qp
    # rcx: shock
    # r8: hybrid
    # xmm0: tiny
    # r9: flux

    mov %rdi, %r14          # r14 = n
    mov %rsi, %r12          # r12 = qm
    mov %rdx, %r13          # r13 = qp
    mov %rcx, %rbx          # rbx = shock
    mov %r8, %r15           # r15 = hybrid
    movsd %xmm0, -8(%rbp)   # tiny at [rbp-8]
    mov %r9, %r11           # r11 = flux

    xor %r10, %r10          # r10 = f (face counter)

.face_loop:
    cmp %r10, %r14
    jl .done

    # Load left state from qp[7*(f)]
    mov %r10, %rax
    imul $56, %rax          # 7 * 8 * f
    
    movsd (%r13,%rax), %xmm1    # rhoL
    movsd 8(%r13,%rax), %xmm2   # uL
    movsd 16(%r13,%rax), %xmm3  # vL
    movsd 24(%r13,%rax), %xmm4  # wL
    movsd 32(%r13,%rax), %xmm5  # pL
    movsd 40(%r13,%rax), %xmm6  # gammaL
    movsd 48(%r13,%rax), %xmm7  # eL

    # Load right state from qm[7*(f+1)]
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax          # 7 * 8 * (f+1)
    
    movsd (%r12,%rax), %xmm8    # rhoR
    movsd 8(%r12,%rax), %xmm9   # uR
    movsd 16(%r12,%rax), %xmm10 # vR
    movsd 24(%r12,%rax), %xmm11 # wR
    movsd 32(%r12,%rax), %xmm12 # pR
    movsd 40(%r12,%rax), %xmm13 # gammaR
    movsd 48(%r12,%rax), %xmm14 # eR

    movsd -8(%rbp), %xmm15  # tiny

    # Check densities and pressures
    xorpd %xmm0, %xmm0
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm0, %xmm1
    jbe .zero_flux
    comisd %xmm15, %xmm8
    jbe .zero_flux
    comisd %xmm0, %xmm8
    jbe .zero_flux
    comisd %xmm15, %xmm5
    jbe .zero_flux
    comisd %xmm0, %xmm5
    jbe .zero_flux
    comisd %xmm15, %xmm12
    jbe .zero_flux
    comisd %xmm0, %xmm12
    jbe .zero_flux

    # Save all state variables to stack
    # [rbp-16] = rhoL, [rbp-24] = uL, [rbp-32] = vL, [rbp-40] = wL
    # [rbp-48] = pL, [rbp-56] = gammaL, [rbp-64] = eL
    # [rbp-72] = rhoR, [rbp-80] = uR, [rbp-88] = vR, [rbp-96] = wR
    # [rbp-104] = pR, [rbp-112] = gammaR, [rbp-120] = eR
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    movsd %xmm4, -40(%rbp)
    movsd %xmm5, -48(%rbp)
    movsd %xmm6, -56(%rbp)
    movsd %xmm7, -64(%rbp)
    movsd %xmm8, -72(%rbp)
    movsd %xmm9, -80(%rbp)
    movsd %xmm10, -88(%rbp)
    movsd %xmm11, -96(%rbp)
    movsd %xmm12, -104(%rbp)
    movsd %xmm13, -112(%rbp)
    movsd %xmm14, -120(%rbp)

    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd -56(%rbp), %xmm0  # gammaL
    mulsd -48(%rbp), %xmm0  # gammaL * pL
    divsd -16(%rbp), %xmm0  # gammaL * pL / rhoL
    sqrtsd %xmm0, %xmm0     # cL
    movsd %xmm0, -128(%rbp) # cL

    movsd -112(%rbp), %xmm0 # gammaR
    mulsd -104(%rbp), %xmm0 # gammaR * pR
    divsd -72(%rbp), %xmm0  # gammaR * pR / rhoR
    sqrtsd %xmm0, %xmm0     # cR
    movsd %xmm0, -136(%rbp) # cR

    # Compute total energies: E = 0.5 * rho * (u^2 + v^2 + w^2) + e
    movsd -24(%rbp), %xmm0  # uL
    mulsd %xmm0, %xmm0      # uL^2
    movsd -32(%rbp), %xmm1  # vL
    mulsd %xmm1, %xmm1      # vL^2
    addsd %xmm1, %xmm0      # uL^2 + vL^2
    movsd -40(%rbp), %xmm1  # wL
    mulsd %xmm1, %xmm1      # wL^2
    addsd %xmm1, %xmm0      # uL^2 + vL^2 + wL^2
    movsd -16(%rbp), %xmm1  # rhoL
    mulsd %xmm1, %xmm0      # rhoL * (u^2 + v^2 + w^2)
    movsd -64(%rbp), %xmm1  # eL
    movl $0x3fe00000, %eax  # 0.5 in high word
    movl $0, %edx           # 0 in low word
    movq %rdx, %xmm2
    movl %eax, 4(%rsp)
    movl $0, (%rsp)
    movsd (%rsp), %xmm2     # 0.5
    mulsd %xmm2, %xmm0      # 0.5 * rhoL * (u^2 + v^2 + w^2)
    addsd %xmm1, %xmm0      # EL
    movsd %xmm0, -144(%rbp) # EL

    movsd -80(%rbp), %xmm0  # uR
    mulsd %xmm0, %xmm0      # uR^2
    movsd -88(%rbp), %xmm1  # vR
    mulsd %xmm1, %xmm1      # vR^2
    addsd %xmm1, %xmm0      # uR^2 + vR^2
    movsd -96(%rbp), %xmm1  # wR
    mulsd %xmm1, %xmm1      # wR^2
    addsd %xmm1, %xmm0      # uR^2 + vR^2 + wR^2
    movsd -72(%rbp), %xmm1  # rhoR
    mulsd %xmm1, %xmm0      # rhoR * (u^2 + v^2 + w^2)
    movsd -120(%rbp), %xmm1 # eR
    movl $0x3fe00000, %eax
    movl $0, %edx
    movq %rdx, %xmm2
    movl %eax, 4(%rsp)
    movl $0, (%rsp)
    movsd (%rsp), %xmm2     # 0.5
    mulsd %xmm2, %xmm0      # 0.5 * rhoR * (u^2 + v^2 + w^2)
    addsd %xmm1, %xmm0      # ER
    movsd %xmm0, -152(%rbp) # ER

    # Compute wave speeds: SL = min(uL - cL, uR - cR), SR = max(uL + cL, uR + cR)
    movsd -24(%rbp), %xmm0  # uL
    movsd -128(%rbp), %xmm1 # cL
    subsd %xmm1, %xmm0      # uL - cL
    
    movsd -80(%rbp), %xmm1  # uR
    movsd -136(%rbp), %xmm2 # cR
    subsd %xmm2, %xmm1      # uR - cR
    
    comisd %xmm1, %xmm0
    movsd %xmm0, %xmm3
    jbe .sl_set
    movsd %xmm1, %xmm3
.sl_set:
    movsd %xmm3, -160(%rbp) # SL

    movsd -24(%rbp), %xmm0  # uL
    movsd -128(%rbp), %xmm1 # cL
    addsd %xmm1, %xmm0      # uL + cL
    
    movsd -80(%rbp), %xmm1  # uR
    movsd -136(%rbp), %xmm2 # cR
    addsd %xmm2, %xmm1      # uR + cR
    
    comisd %xmm0, %xmm1
    movsd %xmm0, %xmm3
    jbe .sr_set
    movsd %xmm1, %xmm3
.sr_set:
    movsd %xmm3, -168(%rbp) # SR

    # Check if hybrid and shock
    test %r15, %r15
    jz .use_hllc_only
    
    mov %r10, %rax
    mov (%rbx,%rax,8), %rcx  # shock[f]
    test %rcx, %rcx
    jnz .use_hlle_solver
    
    mov %r10, %rax
    add $1, %rax
    mov (%rbx,%rax,8), %rcx  # shock[f+1]
    test %rcx, %rcx
    jz .use_hllc_only

.use_hlle_solver:
    # HLLE solver
    movsd -160(%rbp), %xmm0 # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .hlle_left_case
    
    movsd -168(%rbp), %xmm0 # SR
    comisd %xmm1, %xmm0
    jl .hlle_right_case
    
    # HLLE middle case
    jmp .compute_hlle_middle

.hlle_left_case:
    jmp .compute_left_flux

.hlle_right_case:
    jmp .compute_right_flux

.compute_hlle_middle:
    # HLLE: flux = (SR * flux_L - SL * flux_R + SR*SL*(cons_R - cons_L)) / (SR - SL)
    # For simplicity, we'll compute this step by step
    
    # Left conserved vector
    movsd -16(%rbp), %xmm0  # rhoL
    movsd %xmm0, -176(%rbp) # cons_L[0]
    
    movsd -16(%rbp), %xmm0  # rhoL
    movsd -24(%rbp), %xmm1  # uL
    mulsd %xmm0, %xmm1      # rhoL * uL
    movsd %xmm1, 8(%rsp)    # cons_L[1]
    
    movsd -16(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsp)   # cons_L[2]
    
    movsd -16(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsp)   # cons_L[3]
    
    movsd -144(%rbp), %xmm0 # EL
    movsd %xmm0, 32(%rsp)   # cons_L[4]
    
    # Right conserved vector
    movsd -72(%rbp), %xmm0  # rhoR
    movsd %xmm0, 40(%rsp)   # cons_R[0]
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 48(%rsp)   # cons_R[1]
    
    movsd -72(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 56(%rsp)   # cons_R[2]
    
    movsd -72(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 64(%rsp)   # cons_R[3]
    
    movsd -152(%rbp), %xmm0 # ER
    movsd %xmm0, 72(%rsp)   # cons_R[4]
    
    # Compute left and right physical fluxes inline, store in memory temporarily
    # For now, use left flux (simplification)
    jmp .compute_left_flux

.use_hllc_only:
    # HLLC solver
    movsd -160(%rbp), %xmm0 # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .hllc_left_state
    
    # SL < 0: compute contact speed
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    
    movsd -16(%rbp), %xmm0  # rhoL
    movsd -24(%rbp), %xmm1  # uL
    movsd -160(%rbp), %xmm2 # SL
    subsd %xmm1, %xmm2      # SL - uL
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3      # rhoL * uL
    mulsd %xmm2, %xmm3      # rhoL * uL * (SL - uL)
    
    movsd -72(%rbp), %xmm4  # rhoR
    movsd -80(%rbp), %xmm5  # uR
    movsd -168(%rbp), %xmm6 # SR
    subsd %xmm5, %xmm6      # SR - uR
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7      # rhoR * uR
    movsd %xmm7, %xmm14
    mulsd %xmm6, %xmm7      # rhoR * uR * (SR - uR)
    
    subsd %xmm3, %xmm7      # rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    movsd -48(%rbp), %xmm8  # pL
    movsd -104(%rbp), %xmm9 # pR
    subsd %xmm9, %xmm8      # pL - pR
    addsd %xmm8, %xmm7      # numerator for qs
    
    movsd -72(%rbp), %xmm10
    movsd -168(%rbp), %xmm11 # SR
    movsd -80(%rbp), %xmm12
    subsd %xmm12, %xmm11    # SR - uR
    mulsd %xmm10, %xmm11    # rhoR * (SR - uR)
    
    movsd -16(%rbp), %xmm13
    movsd -160(%rbp), %xmm0 # SL
    movsd -24(%rbp), %xmm1
    subsd %xmm1, %xmm0      # SL - uL
    mulsd %xmm13, %xmm0     # rhoL * (SL - uL)
    
    subsd %xmm0, %xmm11     # denominator for qs
    divsd %xmm11, %xmm7     # qs
    movsd %xmm7, -176(%rbp) # qs
    
    # ps = rhoL * (SL - uL) * (qs - uL) + pL
    movsd -16(%rbp), %xmm0
    movsd -160(%rbp), %xmm1 # SL
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1      # SL - uL
    movsd -176(%rbp), %xmm3 # qs
    subsd %xmm2, %xmm3      # qs - uL
    mulsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    movsd -48(%rbp), %xmm4  # pL
    addsd %xmm4, %xmm0      # ps
    movsd %xmm0, 8(%rsp)    # ps
    
    # Check qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm7     # qs vs 0
    jl .hllc_qs_neg
    
    # qs >= 0: left state
    jmp .hllc_left_state

.hllc_qs_neg:
    # Check SR
    movsd -168(%rbp), %xmm0 # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .hllc_right_final
    
    # SR >= 0: right state with S = SR, qs < 0
    movsd -168(%rbp), %xmm0 # S = SR
    movsd %xmm0, 16(%rsp)   # S
    
    movsd -80(%rbp), %xmm1  # uR
    movsd -168(%rbp), %xmm2 # SR
    subsd %xmm1, %xmm2      # SR - uR
    movsd -176(%rbp), %xmm3 # qs
    subsd %xmm3, %xmm2      # SR - qs
    divsd %xmm2, %xmm2      # (SR - uR) / (SR - qs) -- needs fix
    
    # Recompute r properly
    movsd -80(%rbp), %xmm1  # uR
    movsd -168(%rbp), %xmm2 # SR
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3      # SR - uR
    movsd -168(%rbp), %xmm4 # SR
    movsd -176(%rbp), %xmm5 # qs
    subsd %xmm5, %xmm4      # SR - qs
    divsd %xmm4, %xmm3      # r = (SR - uR) / (SR - qs)
    
    jmp .compute_hllc_star

.hllc_left_state:
    movsd -160(%rbp), %xmm0 # S = SL
    movsd %xmm0, 16(%rsp)   # S
    
    # r = (SL - uL) / (SL - qs)
    movsd -160(%rbp), %xmm0 # SL
    movsd -24(%rbp), %xmm1  # uL
    subsd %xmm1, %xmm0      # SL - uL
    movsd -160(%rbp), %xmm1 # SL
    movsd -176(%rbp), %xmm2 # qs
    subsd %xmm2, %xmm1      # SL - qs
    divsd %xmm1, %xmm0      # r
    movsd %xmm0, %xmm3      # r in xmm3
    
    # Compute star state and flux for left
    # This gets the left flux
    jmp .compute_left_flux

.compute_hllc_star:
    movsd %xmm3, 24(%rsp)   # r
    # Star state: (density*r, density*r*qs, density*v*r, density*w*r, E*r + ...)
    # For now, use simplified approach - just output left or right flux
    jmp .compute_right_flux

.hllc_right_final:
    # SR < 0: right flux
    jmp .compute_right_flux

.compute_left_flux:
    # Left physical flux: (rhoL*uL, rhoL*uL^2 + pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
    
    movsd -16(%rbp), %xmm0  # rhoL
    movsd -24(%rbp), %xmm1  # uL
    mulsd %xmm0, %xmm1      # rhoL*uL
    movsd %xmm1, 0(%rsp)    # flux[0]
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1      # uL^2
    mulsd %xmm0, %xmm1      # rhoL*uL^2
    movsd -48(%rbp), %xmm2  # pL
    addsd %xmm2, %xmm1      # rhoL*uL^2 + pL
    movsd %xmm1, 8(%rsp)    # flux[1]
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -32(%rbp), %xmm2  # vL
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, 16(%rsp)   # flux[2]
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -40(%rbp), %xmm2  # wL
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, 24(%rsp)   # flux[3]
    
    movsd -144(%rbp), %xmm0 # EL
    movsd -48(%rbp), %xmm1  # pL
    addsd %xmm1, %xmm0      # EL + pL
    movsd -24(%rbp), %xmm1  # uL
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)   # flux[4]
    
    jmp .store_flux

.compute_right_flux:
    # Right physical flux: (rhoR*uR, rhoR*uR^2 + pR, rhoR*uR*vR, rhoR*uR*wR, (ER+pR)*uR)
    
    movsd -72(%rbp), %xmm0  # rhoR
    movsd -80(%rbp), %xmm1  # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, 0(%rsp)    # flux[0]
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -104(%rbp), %xmm2 # pR
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%rsp)    # flux[1]
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2  # vR
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, 16(%rsp)   # flux[2]
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -96(%rbp), %xmm2  # wR
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, 24(%rsp)   # flux[3]
    
    movsd -152(%rbp), %xmm0 # ER
    movsd -104(%rbp), %xmm1 # pR
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1  # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)   # flux[4]
    
    jmp .store_flux

.zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rsp)
    movsd %xmm0, 8(%rsp)
    movsd %xmm0, 16(%rsp)
    movsd %xmm0, 24(%rsp)
    movsd %xmm0, 32(%rsp)

.store_flux:
    # Store flux at flux[5*f]
    mov %r10, %rax
    imul $40, %rax          # 5 * 8 * f
    
    movsd 0(%rsp), %xmm0
    movsd %xmm0, (%r11,%rax)
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    
    inc %r10
    jmp .face_loop

.done:
    add $176, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
