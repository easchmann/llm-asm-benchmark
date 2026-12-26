    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5

    .text
    .p2align 4
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $256, %rsp

    movsd %xmm0, %xmm15          # tiny
    xorpd %xmm14, %xmm14         # 0.0
    movsd .LC_half(%rip), %xmm13 # 0.5

    movq %rdx, %r12              # &qp[7*f]     = right-face state of cell f-1
    leaq 56(%rsi), %r13          # &qm[7*(f+1)] = left-face state of cell f
    movq %r9, %r14               # &flux[5*f]
    movq %rcx, %r15              # &shock[f]
    leaq 1(%rdi), %r10           # number of faces = n + 1
    xorl %eax, %eax              # f = 0

.Lface_loop:
    cmpq %r10, %rax
    jae .Ldone

    # Zero flux if any density/pressure is in (0, tiny).
    movsd 0(%r12), %xmm0
    ucomisd %xmm14, %xmm0
    jbe .Ltiny_pL
    ucomisd %xmm15, %xmm0
    jb .Lzero_flux
.Ltiny_pL:
    movsd 32(%r12), %xmm0
    ucomisd %xmm14, %xmm0
    jbe .Ltiny_rhoR
    ucomisd %xmm15, %xmm0
    jb .Lzero_flux
.Ltiny_rhoR:
    movsd 0(%r13), %xmm0
    ucomisd %xmm14, %xmm0
    jbe .Ltiny_pR
    ucomisd %xmm15, %xmm0
    jb .Lzero_flux
.Ltiny_pR:
    movsd 32(%r13), %xmm0
    ucomisd %xmm14, %xmm0
    jbe .Lcompute_left
    ucomisd %xmm15, %xmm0
    jb .Lzero_flux

.Lcompute_left:
    movsd 0(%r12), %xmm0         # rhoL
    movsd 8(%r12), %xmm1         # uL
    movsd 16(%r12), %xmm2        # vL
    movsd 24(%r12), %xmm3        # wL
    movsd 32(%r12), %xmm4        # pL
    movsd 40(%r12), %xmm5        # gammaL
    movsd 48(%r12), %xmm6        # internal energy per volume L

    movapd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7          # aL = sqrt(gammaL*pL/rhoL)
    movsd %xmm7, 8(%rsp)

    movapd %xmm1, %xmm8
    mulsd %xmm1, %xmm8           # u^2
    movapd %xmm2, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8           # u^2+v^2
    movapd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8           # u^2+v^2+w^2
    movapd %xmm13, %xmm9
    mulsd %xmm0, %xmm9           # 0.5*rho
    mulsd %xmm8, %xmm9           # 0.5*rho*(u^2+v^2+w^2)
    addsd %xmm6, %xmm9
    movapd %xmm9, %xmm8          # EL
    movsd %xmm8, 0(%rsp)

    movsd %xmm0, 96(%rsp)        # UL[0] = rho
    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, 104(%rsp)       # UL[1] = rho*u
    movapd %xmm0, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, 112(%rsp)      # UL[2] = rho*v
    movapd %xmm0, %xmm11
    mulsd %xmm3, %xmm11
    movsd %xmm11, 120(%rsp)      # UL[3] = rho*w
    movsd %xmm8, 128(%rsp)       # UL[4] = E

    movsd 104(%rsp), %xmm9       # rho*u
    movsd %xmm9, 136(%rsp)       # FL[0]
    movapd %xmm9, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, 144(%rsp)      # FL[1] = rho*u*u + p
    movapd %xmm9, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, 152(%rsp)      # FL[2] = rho*u*v
    movapd %xmm9, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm10, 160(%rsp)      # FL[3] = rho*u*w
    movapd %xmm8, %xmm10
    addsd %xmm4, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 168(%rsp)      # FL[4] = (E+p)*u

    movsd 0(%r13), %xmm0         # rhoR
    movsd 8(%r13), %xmm1         # uR
    movsd 16(%r13), %xmm2        # vR
    movsd 24(%r13), %xmm3        # wR
    movsd 32(%r13), %xmm4        # pR
    movsd 40(%r13), %xmm5        # gammaR
    movsd 48(%r13), %xmm6        # internal energy per volume R

    movapd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7          # aR
    movsd %xmm7, 24(%rsp)

    movapd %xmm1, %xmm8
    mulsd %xmm1, %xmm8
    movapd %xmm2, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movapd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    movapd %xmm13, %xmm9
    mulsd %xmm0, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm6, %xmm9
    movapd %xmm9, %xmm8          # ER
    movsd %xmm8, 16(%rsp)

    movsd %xmm0, 176(%rsp)       # UR[0]
    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, 184(%rsp)       # UR[1]
    movapd %xmm0, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, 192(%rsp)      # UR[2]
    movapd %xmm0, %xmm11
    mulsd %xmm3, %xmm11
    movsd %xmm11, 200(%rsp)      # UR[3]
    movsd %xmm8, 208(%rsp)       # UR[4] = E

    movsd 184(%rsp), %xmm9       # rho*u
    movsd %xmm9, 216(%rsp)       # FR[0]
    movapd %xmm9, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, 224(%rsp)      # FR[1]
    movapd %xmm9, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, 232(%rsp)      # FR[2]
    movapd %xmm9, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm10, 240(%rsp)      # FR[3]
    movapd %xmm8, %xmm10
    addsd %xmm4, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 248(%rsp)      # FR[4]

    # Davis wave speeds.
    movsd 8(%r12), %xmm0
    subsd 8(%rsp), %xmm0         # uL - aL
    movsd 8(%r13), %xmm1
    subsd 24(%rsp), %xmm1        # uR - aR
    minsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)        # SL

    movsd 8(%r12), %xmm0
    addsd 8(%rsp), %xmm0         # uL + aL
    movsd 8(%r13), %xmm1
    addsd 24(%rsp), %xmm1        # uR + aR
    maxsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)        # SR

    testq %r8, %r8
    je .Lhllc_start
    movq 0(%r15), %rcx
    orq 8(%r15), %rcx
    jne .Lhlle_start

.Lhllc_start:
    movsd 32(%rsp), %xmm0        # SL
    ucomisd %xmm14, %xmm0
    jae .Lcopy_FL                # SL >= 0: left physical flux

    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
    #      (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd 0(%r13), %xmm0
    mulsd 8(%r13), %xmm0         # rhoR*uR
    movsd 40(%rsp), %xmm1
    subsd 8(%r13), %xmm1         # SR-uR
    mulsd %xmm1, %xmm0
    movsd 0(%r12), %xmm2
    mulsd 8(%r12), %xmm2         # rhoL*uL
    movsd 32(%rsp), %xmm3
    subsd 8(%r12), %xmm3         # SL-uL
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    addsd 32(%r12), %xmm0        # + pL
    subsd 32(%r13), %xmm0        # - pR

    movsd 40(%rsp), %xmm1
    subsd 8(%r13), %xmm1
    mulsd 0(%r13), %xmm1         # rhoR*(SR-uR)
    movsd 32(%rsp), %xmm2
    subsd 8(%r12), %xmm2
    mulsd 0(%r12), %xmm2         # rhoL*(SL-uL)
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0           # qs
    movsd %xmm0, 48(%rsp)

    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd 32(%rsp), %xmm1
    subsd 8(%r12), %xmm1
    mulsd 0(%r12), %xmm1
    movapd %xmm0, %xmm2
    subsd 8(%r12), %xmm2         # qs-uL
    mulsd %xmm2, %xmm1
    addsd 32(%r12), %xmm1
    movsd %xmm1, 56(%rsp)        # ps

    movsd 48(%rsp), %xmm0        # qs
    ucomisd %xmm14, %xmm0
    jae .Lchoose_left            # qs >= 0: left star, S = SL
    movsd 40(%rsp), %xmm0        # SR
    ucomisd %xmm14, %xmm0
    jae .Lchoose_right           # qs < 0 && SR >= 0: right star, S = SR
    jmp .Lcopy_FR                # SR < 0: right physical flux

.Lchoose_left:
    movq %r12, %r11              # left state
    leaq 96(%rsp), %rsi          # UL
    leaq 136(%rsp), %rdx         # FL
    movsd 32(%rsp), %xmm12       # S = SL
    jmp .Lstar_flux

.Lchoose_right:
    movq %r13, %r11              # right state
    leaq 176(%rsp), %rsi         # UR
    leaq 216(%rsp), %rdx         # FR
    movsd 40(%rsp), %xmm12       # S = SR

.Lstar_flux:
    # Inputs: r11=state, rsi=U*, rdx=F*, xmm12=S.
    movsd 48(%rsp), %xmm0        # qs
    movapd %xmm12, %xmm1
    subsd %xmm0, %xmm1           # S - qs
    movsd 8(%r11), %xmm2         # u
    movapd %xmm12, %xmm3
    subsd %xmm2, %xmm3           # S - u
    divsd %xmm1, %xmm3           # r = (S-u)/(S-qs)

    movsd 0(%r11), %xmm4         # rho
    mulsd %xmm3, %xmm4           # star0 = rho*r
    movapd %xmm4, %xmm5
    subsd 0(%rsi), %xmm5
    mulsd %xmm12, %xmm5
    addsd 0(%rdx), %xmm5
    movsd %xmm5, 0(%r14)

    movapd %xmm4, %xmm5
    mulsd %xmm0, %xmm5           # star1 = rho*r*qs
    movapd %xmm5, %xmm6
    subsd 8(%rsi), %xmm6
    mulsd %xmm12, %xmm6
    addsd 8(%rdx), %xmm6
    movsd %xmm6, 8(%r14)

    movapd %xmm4, %xmm5
    mulsd 16(%r11), %xmm5        # star2 = rho*v*r
    movapd %xmm5, %xmm6
    subsd 16(%rsi), %xmm6
    mulsd %xmm12, %xmm6
    addsd 16(%rdx), %xmm6
    movsd %xmm6, 16(%r14)

    movapd %xmm4, %xmm5
    mulsd 24(%r11), %xmm5        # star3 = rho*w*r
    movapd %xmm5, %xmm6
    subsd 24(%rsi), %xmm6
    mulsd %xmm12, %xmm6
    addsd 24(%rdx), %xmm6
    movsd %xmm6, 24(%r14)

    movsd 32(%rsi), %xmm5        # E
    mulsd %xmm3, %xmm5           # E*r
    movsd 56(%rsp), %xmm6        # ps
    mulsd %xmm0, %xmm6           # ps*qs
    movsd 32(%r11), %xmm7        # p
    mulsd 8(%r11), %xmm7         # p*u
    subsd %xmm7, %xmm6
    divsd %xmm1, %xmm6           # (ps*qs - p*u)/(S-qs)
    addsd %xmm6, %xmm5           # star4
    movapd %xmm5, %xmm6
    subsd 32(%rsi), %xmm6
    mulsd %xmm12, %xmm6
    addsd 32(%rdx), %xmm6
    movsd %xmm6, 32(%r14)
    jmp .Lnext_face

.Lcopy_FL:
    xorl %ecx, %ecx
.Lcopy_FL_loop:
    movsd 136(%rsp,%rcx), %xmm0
    movsd %xmm0, 0(%r14,%rcx)
    addq $8, %rcx
    cmpq $40, %rcx
    jb .Lcopy_FL_loop
    jmp .Lnext_face

.Lcopy_FR:
    xorl %ecx, %ecx
.Lcopy_FR_loop:
    movsd 216(%rsp,%rcx), %xmm0
    movsd %xmm0, 0(%r14,%rcx)
    addq $8, %rcx
    cmpq $40, %rcx
    jb .Lcopy_FR_loop
    jmp .Lnext_face

.Lhlle_start:
    movsd 32(%rsp), %xmm0        # SL
    ucomisd %xmm14, %xmm0
    ja .Lcopy_FL                 # SL > 0
    movsd 40(%rsp), %xmm0        # SR
    ucomisd %xmm14, %xmm0
    jb .Lcopy_FR                 # SR < 0

    movsd 40(%rsp), %xmm0        # SR
    movsd 32(%rsp), %xmm1        # SL
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2           # SR-SL
    movapd %xmm0, %xmm3
    mulsd %xmm1, %xmm3           # SR*SL

    xorl %ecx, %ecx
.Lhlle_mix_loop:
    movsd 136(%rsp,%rcx), %xmm4  # FL[j]
    mulsd %xmm0, %xmm4           # SR*FL[j]
    movsd 216(%rsp,%rcx), %xmm5  # FR[j]
    mulsd %xmm1, %xmm5           # SL*FR[j]
    subsd %xmm5, %xmm4
    movsd 176(%rsp,%rcx), %xmm5  # UR[j]
    subsd 96(%rsp,%rcx), %xmm5   # UR[j]-UL[j]
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, 0(%r14,%rcx)
    addq $8, %rcx
    cmpq $40, %rcx
    jb .Lhlle_mix_loop
    jmp .Lnext_face

.Lzero_flux:
    movsd %xmm14, 0(%r14)
    movsd %xmm14, 8(%r14)
    movsd %xmm14, 16(%r14)
    movsd %xmm14, 24(%r14)
    movsd %xmm14, 32(%r14)

.Lnext_face:
    addq $56, %r12
    addq $56, %r13
    addq $40, %r14
    addq $8, %r15
    incq %rax
    jmp .Lface_loop

.Ldone:
    addq $256, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
    .size spark_riemann, .-spark_riemann

    .section .note.GNU-stack,"",@progbits
