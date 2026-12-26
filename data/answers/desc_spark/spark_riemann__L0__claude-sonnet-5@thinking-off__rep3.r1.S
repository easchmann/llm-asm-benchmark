.text
.globl spark_riemann
.type spark_riemann,@function

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#                     long hybrid, double tiny, double *flux)
# Args: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

spark_riemann:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # 6 pushes = 48 bytes; stack was 16-aligned at entry (rsp%16==8 after call),
    # so after 6 pushes rsp%16==8+48=56%16=8 -> need +8 to align, then locals.
    sub $8, %rsp
    sub $0x100, %rsp     # local scratch area (0x100 bytes)

    mov %rdi, %r12        # n
    mov %rsi, %r13        # qm
    mov %rdx, %r14        # qp
    mov %rcx, %r15        # shock
    mov %r8, %rbx         # hybrid
    mov %r9, %rbp         # flux
    movsd %xmm0, 0xF0(%rsp)   # tiny

    xor %r10, %r10        # f = 0

.Lloop:
    cmp %r12, %r10
    jg .Ldone

    # L = qp + 7*f
    mov %r10, %rax
    imul $7, %rax, %rax
    lea (%r14, %rax, 8), %r8     # L pointer -> r8

    # R = qm + 7*(f+1)
    lea 1(%r10), %rax
    imul $7, %rax, %rax
    lea (%r13, %rax, 8), %r9     # R pointer -> r9

    # F = flux + 5*f
    mov %r10, %rax
    imul $5, %rax, %rax
    lea (%rbp, %rax, 8), %r11    # F pointer -> r11

    # Load scalar values for tiny check
    movsd 0(%r8), %xmm0   # rL
    movsd 32(%r8), %xmm2  # pL
    movsd 0(%r9), %xmm3   # rR
    movsd 32(%r9), %xmm5  # pR
    movsd 0xF0(%rsp), %xmm6  # tiny

    xor %eax, %eax

    ucomisd %xmm6, %xmm0
    jae 1f
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm0
    jbe 1f
    mov $1, %eax
1:
    test %eax, %eax
    jnz .Ltiny_zero

    ucomisd %xmm6, %xmm3
    jae 2f
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm3
    jbe 2f
    mov $1, %eax
2:
    test %eax, %eax
    jnz .Ltiny_zero

    ucomisd %xmm6, %xmm2
    jae 3f
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm2
    jbe 3f
    mov $1, %eax
3:
    test %eax, %eax
    jnz .Ltiny_zero

    ucomisd %xmm6, %xmm5
    jae 4f
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm5
    jbe 4f
    mov $1, %eax
4:
    test %eax, %eax
    jnz .Ltiny_zero

    jmp .Lcompute

.Ltiny_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
    jmp .Lnext

# ---------------------------------------------------------------------
# Stack scratch layout (all offsets from rsp), computed once per face:
#   0x00: SL      0x08: SR
#   0x10: UL0 (rL)       0x18: UL1 (rL*uL)   0x20: UL2 (rL*vLy)
#   0x28: UL3 (rL*vLz)   0x30: UL4
#   0x38: UR0 (rR)       0x40: UR1 (rR*uR)   0x48: UR2 (rR*vRy)
#   0x50: UR3 (rR*vRz)   0x58: UR4
#   0x60: FL0  0x68: FL1  0x70: FL2  0x78: FL3  0x80: FL4
#   0x88: FR0  0x90: FR1  0x98: FR2  0xA0: FR3  0xA8: FR4
#   0xB0: qs   0xB8: ps
#   0xF0: tiny (kept, unused after tiny check but preserved)
# ---------------------------------------------------------------------

.Lcompute:
    movsd 0(%r8), %xmm0   # rL
    movsd 8(%r8), %xmm1   # uL
    movsd 16(%r8), %xmm2  # vLy
    movsd 24(%r8), %xmm3  # vLz
    movsd 32(%r8), %xmm4  # pL
    movsd 40(%r8), %xmm5  # gammaL
    movsd 48(%r8), %xmm6  # rhoeL

    movsd 0(%r9), %xmm8   # rR
    movsd 8(%r9), %xmm9   # uR
    movsd 16(%r9), %xmm10 # vRy
    movsd 24(%r9), %xmm11 # vRz
    movsd 32(%r9), %xmm12 # pR
    movsd 40(%r9), %xmm13 # gammaR
    movsd 48(%r9), %xmm14 # rhoeR

    # cL = sqrt(gammaL*pL/rL)
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    sqrtsd %xmm5, %xmm5   # cL

    # cR = sqrt(gammaR*pR/rR)
    mulsd %xmm12, %xmm13
    divsd %xmm8, %xmm13
    sqrtsd %xmm13, %xmm13 # cR

    # SL = min(uL-cL, uR-cR)
    movsd %xmm1, %xmm15
    subsd %xmm5, %xmm15   # uL-cL
    movsd %xmm9, %xmm7
    subsd %xmm13, %xmm7   # uR-cR
    movapd %xmm15, %xmm6
    minsd %xmm7, %xmm6    # SL
    movsd %xmm6, 0x00(%rsp)

    # SR = max(uL+cL, uR+cR)
    movsd %xmm1, %xmm14
    addsd %xmm5, %xmm14   # uL+cL
    movsd %xmm9, %xmm5
    addsd %xmm13, %xmm5   # uR+cR
    movapd %xmm14, %xmm13
    maxsd %xmm5, %xmm13   # SR
    movsd %xmm13, 0x08(%rsp)

    # --- Left state U, F ---
    movsd 0(%r8), %xmm0   # rL
    movsd 8(%r8), %xmm1   # uL
    movsd 16(%r8), %xmm2  # vLy
    movsd 24(%r8), %xmm3  # vLz
    movsd 32(%r8), %xmm4  # pL
    movsd 48(%r8), %xmm5  # rhoeL

    movsd %xmm0, 0x10(%rsp)   # UL0

    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 0x18(%rsp)   # UL1

    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 0x20(%rsp)   # UL2

    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 0x28(%rsp)   # UL3

    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6        # u2L
    movsd %xmm0, %xmm7
    mulsd %xmm6, %xmm7
    mulsd .Lhalf(%rip), %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, 0x30(%rsp)   # UL4

    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 0x60(%rsp)   # FL0
    movsd %xmm7, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, 0x68(%rsp)   # FL1
    movsd %xmm7, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm9, 0x70(%rsp)   # FL2
    movsd %xmm7, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, 0x78(%rsp)   # FL3
    movsd 0x30(%rsp), %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, 0x80(%rsp)   # FL4

    # --- Right state U, F ---
    movsd 0(%r9), %xmm0   # rR
    movsd 8(%r9), %xmm1   # uR
    movsd 16(%r9), %xmm2  # vRy
    movsd 24(%r9), %xmm3  # vRz
    movsd 32(%r9), %xmm4  # pR
    movsd 48(%r9), %xmm5  # rhoeR

    movsd %xmm0, 0x38(%rsp)   # UR0

    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 0x40(%rsp)   # UR1

    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 0x48(%rsp)   # UR2

    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 0x50(%rsp)   # UR3

    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6        # u2R
    movsd %xmm0, %xmm7
    mulsd %xmm6, %xmm7
    mulsd .Lhalf(%rip), %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, 0x58(%rsp)   # UR4

    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 0x88(%rsp)   # FR0
    movsd %xmm7, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, 0x90(%rsp)   # FR1
    movsd %xmm7, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm9, 0x98(%rsp)   # FR2
    movsd %xmm7, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, 0xA0(%rsp)   # FR3
    movsd 0x58(%rsp), %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, 0xA8(%rsp)   # FR4

    # hybrid shock check
    cmp $0, %rbx
    je .Lno_hybrid
    mov 0(%r15, %r10, 8), %rax
    lea 1(%r10), %rdx
    mov 0(%r15, %rdx, 8), %rdx
    or %rdx, %rax
    cmp $0, %rax
    je .Lno_hybrid

    # hybrid HLL branch
    movsd 0x00(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lhll_FL
    movsd 0x08(%rsp), %xmm0   # SR
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    ja .Lhll_FR
    # middle case: F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v]))/(SR-SL)
    movsd 0x00(%rsp), %xmm1  # SL
    movsd 0x08(%rsp), %xmm2  # SR
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3        # SR-SL
    mov $0, %ecx
.Lhll_loop:
    mov %rcx, %rax
    lea 0x60(%rsp), %rdx
    movsd (%rdx, %rax, 8), %xmm4   # FL[v]
    lea 0x88(%rsp), %rdx
    movsd (%rdx, %rax, 8), %xmm5   # FR[v]
    lea 0x10(%rsp), %rdx
    movsd (%rdx, %rax, 8), %xmm6   # UL[v]
    lea 0x38(%rsp), %rdx
    movsd (%rdx, %rax, 8), %xmm7   # UR[v]

    movsd %xmm2, %xmm8
    mulsd %xmm4, %xmm8   # SR*FL
    movsd %xmm1, %xmm9
    mulsd %xmm5, %xmm9   # SL*FR
    subsd %xmm9, %xmm8   # SR*FL - SL*FR
    movsd %xmm7, %xmm9
    subsd %xmm6, %xmm9   # UR-UL
    movsd %xmm2, %xmm10
    mulsd %xmm1, %xmm10  # SR*SL
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm8
    divsd %xmm3, %xmm8
    movsd %xmm8, (%r11, %rax, 8)

    inc %rcx
    cmp $5, %rcx
    jl .Lhll_loop
    jmp .Lnext

.Lhll_FL:
    mov $0, %ecx
.Lhll_FL_loop:
    lea 0x60(%rsp), %rdx
    movsd (%rdx, %rcx, 8), %xmm0
    movsd %xmm0, (%r11, %rcx, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lhll_FL_loop
    jmp .Lnext

.Lhll_FR:
    mov $0, %ecx
.Lhll_FR_loop:
    lea 0x88(%rsp), %rdx
    movsd (%rdx, %rcx, 8), %xmm0
    movsd %xmm0, (%r11, %rcx, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lhll_FR_loop
    jmp .Lnext

.Lno_hybrid:
    movsd 0x00(%rsp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lnot_SL_pos
    mov $0, %ecx
.Lcopy_FL_loop:
    lea 0x60(%rsp), %rdx
    movsd (%rdx, %rcx, 8), %xmm0
    movsd %xmm0, (%r11, %rcx, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lcopy_FL_loop
    jmp .Lnext

.Lnot_SL_pos:
    # compute qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    movsd 0x38(%rsp), %xmm0   # rR
    movsd 8(%r9), %xmm1       # uR
    movsd 0x08(%rsp), %xmm2   # SR
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3        # SR-uR  (nR)
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4         # rR*uR*(SR-uR)

    movsd 0(%r8), %xmm5        # rL
    movsd 8(%r8), %xmm6        # uL
    movsd 0x00(%rsp), %xmm7    # SL
    movsd %xmm7, %xmm8
    subsd %xmm6, %xmm8         # SL-uL  (nL)
    movsd %xmm5, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9          # rL*uL*(SL-uL)

    subsd %xmm9, %xmm4          # numerator part
    movsd 32(%r8), %xmm10        # pL
    addsd %xmm10, %xmm4
    movsd 32(%r9), %xmm11        # pR
    subsd %xmm11, %xmm4          # numerator

    movsd %xmm0, %xmm12
    mulsd %xmm3, %xmm12           # rR*(SR-uR)
    movsd %xmm5, %xmm13
    mulsd %xmm8, %xmm13            # rL*(SL-uL)
    subsd %xmm13, %xmm12           # denom

    movsd %xmm4, %xmm14
    divsd %xmm12, %xmm14           # qs
    movsd %xmm14, 0xB0(%rsp)        # store qs

    # ps = rL*nL*(qs-uL) + pL
    movsd %xmm14, %xmm2
    subsd 8(%r8), %xmm2    # qs - uL
    movsd 0(%r8), %xmm4
    mulsd %xmm8, %xmm4      # rL*nL
    mulsd %xmm2, %xmm4
    addsd 32(%r8), %xmm4    # ps
    movsd %xmm4, 0xB8(%rsp) # store ps

    # check qs >= 0
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm14
    jb .Lcheck_SR

    # ----- qs >= 0 branch: use L side -----
    # nL = xmm8 (still valid), dL = SL - qs
    movsd 0x00(%rsp), %xmm0   # SL
    subsd %xmm14, %xmm0        # dL
    movsd %xmm8, %xmm1         # nL
    divsd %xmm0, %xmm1         # nL/dL  -> xmm1

    movsd 0(%r8), %xmm2        # rL
    mulsd %xmm1, %xmm2          # US0 = UL0*nL/dL
    movsd %xmm2, %xmm3
    mulsd %xmm14, %xmm3          # US1 = US0*qs

    movsd 0(%r8), %xmm4
    mulsd 16(%r8), %xmm4         # rL*vLy  (UL2)
    mulsd %xmm1, %xmm4            # US2

    movsd 0(%r8), %xmm5
    mulsd 24(%r8), %xmm5         # rL*vLz  (UL3)
    mulsd %xmm1, %xmm5            # US3

    movsd 0x30(%rsp), %xmm6     # UL4
    mulsd %xmm1, %xmm6            # UL4*nL/dL
    movsd 0xB8(%rsp), %xmm7      # ps
    mulsd %xmm14, %xmm7           # ps*qs
    movsd 32(%r8), %xmm9
    mulsd 8(%r8), %xmm9           # pL*uL
    subsd %xmm9, %xmm7            # ps*qs - pL*uL
    divsd %xmm0, %xmm7            # / dL
    addsd %xmm7, %xmm6             # US4

    # Now: US0=xmm2, US1=xmm3, US2=xmm4, US3=xmm5, US4=xmm6
    # U = UL (stored 0x10..0x30), FF = FL (stored 0x60..0x80), S = SL (0x00)
    movsd 0x00(%rsp), %xmm14   # S

    movsd %xmm2, %xmm0
    subsd 0x10(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x60(%rsp), %xmm0
    movsd %xmm0, 0(%r11)

    movsd %xmm3, %xmm0
    subsd 0x18(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x68(%rsp), %xmm0
    movsd %xmm0, 8(%r11)

    movsd %xmm4, %xmm0
    subsd 0x20(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x70(%rsp), %xmm0
    movsd %xmm0, 16(%r11)

    movsd %xmm5, %xmm0
    subsd 0x28(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x78(%rsp), %xmm0
    movsd %xmm0, 24(%r11)

    movsd %xmm6, %xmm0
    subsd 0x30(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x80(%rsp), %xmm0
    movsd %xmm0, 32(%r11)

    jmp .Lnext

.Lcheck_SR:
    movsd 0x08(%rsp), %xmm1    # SR
    xorpd %xmm4, %xmm4
    ucomisd %xmm4, %xmm1
    jb .Luse_FR

    # ----- SR >= 0 branch: use R side -----
    movsd 0xB0(%rsp), %xmm14   # qs
    movsd 0x08(%rsp), %xmm0    # SR
    subsd %xmm14, %xmm0         # dR
    movsd 0x08(%rsp), %xmm7     # SR
    subsd 8(%r9), %xmm7          # nR = SR - uR
    movsd %xmm7, %xmm1
    divsd %xmm0, %xmm1           # nR/dR

    movsd 0(%r9), %xmm2          # rR
    mulsd %xmm1, %xmm2             # US0
    movsd %xmm2, %xmm3
    mulsd %xmm14, %xmm3             # US1

    movsd 0(%r9), %xmm4
    mulsd 16(%r9), %xmm4            # rR*vRy (UR2)
    mulsd %xmm1, %xmm4               # US2

    movsd 0(%r9), %xmm5
    mulsd 24(%r9), %xmm5            # rR*vRz (UR3)
    mulsd %xmm1, %xmm5               # US3

    movsd 0x58(%rsp), %xmm6       # UR4
    mulsd %xmm1, %xmm6               # UR4*nR/dR
    movsd 0xB8(%rsp), %xmm9         # ps
    mulsd %xmm14, %xmm9              # ps*qs
    movsd 32(%r9), %xmm10
    mulsd 8(%r9), %xmm10              # pR*uR
    subsd %xmm10, %xmm9               # ps*qs - pR*uR
    divsd %xmm0, %xmm9                # / dR
    addsd %xmm9, %xmm6                 # US4

    movsd 0x08(%rsp), %xmm14    # S = SR

    movsd %xmm2, %xmm0
    subsd 0x38(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x88(%rsp), %xmm0
    movsd %xmm0, 0(%r11)

    movsd %xmm3, %xmm0
    subsd 0x40(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x90(%rsp), %xmm0
    movsd %xmm0, 8(%r11)

    movsd %xmm4, %xmm0
    subsd 0x48(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x98(%rsp), %xmm0
    movsd %xmm0, 16(%r11)

    movsd %xmm5, %xmm0
    subsd 0x50(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 0xA0(%rsp), %xmm0
    movsd %xmm0, 24(%r11)

    movsd %xmm6, %xmm0
    subsd 0x58(%rsp), %xmm0
    mulsd %xmm14, %xmm0
    addsd 0xA8(%rsp), %xmm0
    movsd %xmm0, 32(%r11)

    jmp .Lnext

.Luse_FR:
    mov $0, %ecx
.Luse_FR_loop:
    lea 0x88(%rsp), %rdx
    movsd (%rdx, %rcx, 8), %xmm0
    movsd %xmm0, (%r11, %rcx, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Luse_FR_loop
    jmp .Lnext

.Lnext:
    inc %r10
    jmp .Lloop

.Ldone:
    add $0x100, %rsp
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size spark_riemann, .-spark_riemann

.section .rodata
.align 16
.Lhalf:
    .double 0.5
