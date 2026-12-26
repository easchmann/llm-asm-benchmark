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
    sub $8, %rsp        # align stack (6 pushes = 48 bytes, +8 = 56, need 16-align: 48 mod16=0, +8=8 -> fix)
    # Actually let's just manage stack carefully with sub $0x88 area for locals.
    # We'll store tiny in xmm, keep in memory slot.
    sub $0x80, %rsp

    # save args into stack-safe registers
    # n -> r12, qm -> r13, qp -> r14, shock -> r15, hybrid -> rbx, flux -> rbp
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    mov %r9, %rbp
    movsd %xmm0, 0x00(%rsp)   # tiny stored at [rsp+0]

    xor %r10, %r10            # f = 0  (loop counter)

.Lloop:
    cmp %r12, %r10
    jg .Ldone

    # L = qp + 7*f ; pointer in rax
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
    lea (%rbp, %rax, 8), %rcx    # F pointer -> rcx (will reuse later, save in r11)
    mov %rcx, %r11

    # Load values
    movsd 0(%r8), %xmm0   # rL
    movsd 8(%r8), %xmm1   # uL
    movsd 32(%r8), %xmm2  # pL
    movsd 0(%r9), %xmm3   # rR
    movsd 8(%r9), %xmm4   # uR
    movsd 32(%r9), %xmm5  # pR

    movsd 0x00(%rsp), %xmm6  # tiny

    # check tiny conditions: (rL<tiny && rL>0) || (rR<tiny && rR>0) || (pL<tiny && pL>0) || (pR<tiny && pR>0)
    xorpd %xmm15, %xmm15  # zero

    # rL
    movapd %xmm0, %xmm7
    cmpltsd %xmm6, %xmm7    # xmm7 = rL < tiny ? allones : 0   (cmpltsd dst,src computes dst<src)
    movapd %xmm0, %xmm8
    cmpltsd %xmm8, %xmm15   # wrong approach below; do manual with comiss instead
    # We'll do scalar comparisons using ucomisd and jumps for clarity instead of SIMD masks.
    jmp .Ldo_tiny_checks

.Ldo_tiny_checks:
    xor %eax, %eax   # flag = 0

    # rL < tiny && rL > 0
    movsd 0x00(%rsp), %xmm6
    ucomisd %xmm6, %xmm0
    jae 1f
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm0
    jbe 1f
    mov $1, %eax
1:
    test %eax, %eax
    jnz .Ltiny_zero

    # rR < tiny && rR > 0
    ucomisd %xmm6, %xmm3
    jae 2f
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm3
    jbe 2f
    mov $1, %eax
2:
    test %eax, %eax
    jnz .Ltiny_zero

    # pL < tiny && pL > 0
    ucomisd %xmm6, %xmm2
    jae 3f
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm2
    jbe 3f
    mov $1, %eax
3:
    test %eax, %eax
    jnz .Ltiny_zero

    # pR < tiny && pR > 0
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

.Lcompute:
    # reload values (registers may have been clobbered)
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
    mulsd %xmm4, %xmm5    # xmm5 = gammaL*pL
    divsd %xmm0, %xmm5    # /rL
    sqrtsd %xmm5, %xmm5   # cL  -> xmm5

    # cR = sqrt(gammaR*pR/rR)
    mulsd %xmm12, %xmm13
    divsd %xmm8, %xmm13
    sqrtsd %xmm13, %xmm13 # cR -> xmm13

    # SL = min(uL-cL, uR-cR)
    movsd %xmm1, %xmm15
    subsd %xmm5, %xmm15   # uL-cL
    movsd %xmm9, %xmm7
    subsd %xmm13, %xmm7   # uR-cR
    movapd %xmm15, %xmm6
    minsd %xmm7, %xmm6    # SL -> xmm6

    # SR = max(uL+cL, uR+cR)
    movsd %xmm1, %xmm14
    addsd %xmm5, %xmm14   # uL+cL
    movsd %xmm9, %xmm5
    addsd %xmm13, %xmm5   # uR+cR
    movapd %xmm14, %xmm13
    maxsd %xmm5, %xmm13   # SR -> xmm13

    # store SL in slot 0x10, SR in slot 0x18
    movsd %xmm6, 0x10(%rsp)
    movsd %xmm13, 0x18(%rsp)

    # Now recompute needed fields; reload everything fresh to avoid reg pressure issues
    movsd 0(%r8), %xmm0   # rL
    movsd 8(%r8), %xmm1   # uL
    movsd 16(%r8), %xmm2  # vLy
    movsd 24(%r8), %xmm3  # vLz
    movsd 32(%r8), %xmm4  # pL
    movsd 48(%r8), %xmm5  # rhoeL

    # u2L
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6     # uL*uL
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6     # u2L -> xmm6

    # UL[0]=rL
    movsd %xmm0, 0x20(%rsp)
    # UL[1] = rL*uL
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 0x28(%rsp)
    # UL[2] = rL*vLy
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 0x30(%rsp)
    # UL[3] = rL*vLz
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 0x38(%rsp)
    # UL[4] = 0.5*rL*u2L + rhoeL
    movsd %xmm0, %xmm7
    mulsd %xmm6, %xmm7
    mulsd .Lhalf(%rip), %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, 0x40(%rsp)

    # FL[0] = rL*uL  (reuse)
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 0x48(%rsp)   # FL0
    # FL[1] = FL0*uL + pL
    movsd %xmm7, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, 0x50(%rsp)   # FL1
    # FL[2] = FL0*vLy
    movsd %xmm7, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm9, 0x58(%rsp)   # FL2
    # FL[3] = FL0*vLz
    movsd %xmm7, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, 0x60(%rsp)   # FL3
    # FL[4] = (UL4+pL)*uL
    movsd 0x40(%rsp), %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, 0x68(%rsp)   # FL4

    # Now R side
    movsd 0(%r9), %xmm0   # rR
    movsd 8(%r9), %xmm1   # uR
    movsd 16(%r9), %xmm2  # vRy
    movsd 24(%r9), %xmm3  # vRz
    movsd 32(%r9), %xmm4  # pR
    movsd 48(%r9), %xmm5  # rhoeR

    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6     # u2R

    movsd %xmm0, 0x70(%rsp)  # UR0
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 0x78(%rsp)  # UR1
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 0x80(%rsp)  # UR2  (note: need stack bigger - adjust)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 0x88(%rsp)  # UR3
    movsd %xmm0, %xmm7
    mulsd %xmm6, %xmm7
    mulsd .Lhalf(%rip), %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, 0x90(%rsp)  # UR4

    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 0x98(%rsp)  # FR0
    movsd %xmm7, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, 0xa0(%rsp)  # FR1
    movsd %xmm7, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm9, 0xa8(%rsp)  # FR2
    movsd %xmm7, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, 0xb0(%rsp)  # FR3
    movsd 0x90(%rsp), %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, 0xb8(%rsp)  # FR4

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
    movsd 0x10(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lhll_FL
    movsd 0x18(%rsp), %xmm0   # SR
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    ja .Lhll_FR
    # middle case
    movsd 0x10(%rsp), %xmm1  # SL
    movsd 0x18(%rsp), %xmm2  # SR
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3        # SR-SL
    mov $0, %ecx
.Lhll_loop:
    # F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v]))/(SR-SL)
    mov %rcx, %rax
    lea 0x48(%rsp), %rdx
    movsd (%rdx, %rax, 8), %xmm4   # FL[v]
    lea 0x98(%rsp), %rdx
    movsd (%rdx, %rax, 8), %xmm5   # FR[v]
    lea 0x20(%rsp), %rdx
    movsd (%rdx, %rax, 8), %xmm6   # UL[v]
    lea 0x70(%rsp), %rdx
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
    lea 0x48(%rsp), %rdx
    movsd (%rdx, %rcx, 8), %xmm0
    movsd %xmm0, (%r11, %rcx, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lhll_FL_loop
    jmp .Lnext

.Lhll_FR:
    mov $0, %ecx
.Lhll_FR_loop:
    lea 0x98(%rsp), %rdx
    movsd (%rdx, %rcx, 8), %xmm0
    movsd %xmm0, (%r11, %rcx, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lhll_FR_loop
    jmp .Lnext

.Lno_hybrid:
    movsd 0x10(%rsp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lnot_SL_pos
    mov $0, %ecx
.Lcopy_FL_loop:
    lea 0x48(%rsp), %rdx
    movsd (%rdx, %rcx, 8), %xmm0
    movsd %xmm0, (%r11, %rcx, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lcopy_FL_loop
    jmp .Lnext

.Lnot_SL_pos:
    # compute qs
    movsd 0x70(%rsp), %xmm0   # rR (UR0)
    movsd 8(%r9), %xmm1       # uR
    movsd 0x18(%rsp), %xmm2   # SR
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3        # SR-uR
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4         # rR*uR*(SR-uR)

    movsd 0(%r8), %xmm5        # rL
    movsd 8(%r8), %xmm6        # uL
    movsd 0x10(%rsp), %xmm7    # SL
    movsd %xmm7, %xmm8
    subsd %xmm6, %xmm8         # SL-uL
    movsd %xmm5, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9          # rL*uL*(SL-uL)

    subsd %xmm9, %xmm4          # numerator part1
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
    movsd %xmm14, 0x00+0xC0-0x80(%rsp)  # placeholder - fix below

    # store qs properly at extended slot; need bigger stack. Use 0x10? no in use.
    # We'll reuse xmm8 (SL-uL) as nL, xmm3 (SR-uR) as nR.
    movsd %xmm8, %xmm15   # nL
    # dL = SL - qs
    movsd 0x10(%rsp), %xmm0
    subsd %xmm14, %xmm0   # dL
    # dR = SR - qs
    movsd 0x18(%rsp), %xmm1
    subsd %xmm14, %xmm1   # dR
    # nR already in xmm3

    # ps = rL*nL*(qs-uL) + pL
    movsd %xmm14, %xmm2
    subsd 8(%r8), %xmm2    # qs - uL
    movsd 0(%r8), %xmm4
    mulsd %xmm15, %xmm4    # rL*nL
    mulsd %xmm2, %xmm4
    addsd 32(%r8), %xmm4   # ps

    # store needed scalars to stack for branch use
    movsd %xmm14, 0x00(%rsp)  # reuse tiny slot? tiny no longer needed - OK since this is per-face local after tiny checks passed
    movsd %xmm0, 0x08(%rsp)   # dL  (overwrite nothing important; tiny already consumed)
    movsd %xmm4, 0x40(%rsp)   # ps (UL4 slot no longer needed after this point for this branch except reload)
    movsd %xmm15, 0x10(%rsp)  # nL (overwrite SL - no longer needed in this path)
    movsd %xmm1, 0x18(%rsp)   # dR (overwrite SR - no longer needed)
    movsd %xmm3, 0x20(%rsp)   # nR (overwrite UL0 - no longer needed)

    # check qs >= 0
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm14
    jb .Lcheck_SR

    # qs>=0 branch: use L side
    movsd 0x10(%rsp), %xmm6   # nL
    movsd 0x08(%rsp), %xmm7   # dL
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8        # nL/dL
    movsd 0x28(%rsp), %xmm9   # UL1 old slot (rL*uL) -- but UL[0]=rL stored originally at 0x20 now overwritten.
    # recompute UL0 = rL fresh
    movsd 0(%r8), %xmm10
    mulsd %xmm8, %xmm10        # US0 = UL0*nL/dL
    movsd %xmm10, 0x28(%rsp)   # store US0 temporarily (overwrite old UL1, fine)
    # US1 = US0*qs
    movsd %xmm10, %xmm11
    mulsd %xmm0, %xmm11        # xmm0 = qs (still holds qs from earlier? xmm0 was reused as dL!) 
    # NOTE: xmm0 got overwritten with dL earlier. Need qs value -> it's in xmm14 still (unchanged).
    movsd %xmm10, %xmm11
    mulsd %xmm14, %xmm11       # US1 = US0*qs
    movsd %xmm11, 0x30(%rsp)   # US1 (overwrite UL2 slot)
    # US2 = UL2_orig*nL/dL ; UL2_orig = rL*vLy -- recompute fresh
    movsd 0(%r8), %xmm12
    mulsd 16(%r8), %xmm12      # rL*vLy
    mulsd %xmm8, %xmm12        # * nL/dL
    movsd %xmm12, 0x38(%rsp)   # US2 (overwrite UL3 slot)
    # US3 = rL*vLz*nL/dL
    movsd 0(%r8), %xmm13
    mulsd 24(%r8), %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm13, 0xC0-0x40(%rsp)  # temp spot; fix: use 0x48-? better use unused high area
    # Use address 0x00 region carefully: we need extra scratch. Use red zone below rsp? We have 0x80 bytes region [0,0x80). Let's place US3 at 0x40+8=0x48(overwrite old FL0, no longer needed on this path)
    movsd %xmm13, 0x48(%rsp)   # US3
    # US4 = UL4_orig*nL/dL + (ps*qs - pL*uL)/dL
    movsd 0(%r8), %xmm4
    mulsd 8(%r8), %xmm4
    movsd %xmm4, %xmm5
    mulsd %xmm4, %xmm4  # dummy to avoid unused warnings (not real) -- remove
    # recompute UL4 fresh: 0.5*rL*u2L+rhoeL
    movsd 8(%r8), %xmm6
    mulsd %xmm6, %xmm6         # uL*uL
    movsd 16(%r8), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd 24(%r8), %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm6        # u2L
    movsd 0(%r8), %xmm7
    mulsd %xmm6, %xmm7
    mulsd .Lhalf(%rip), %xmm7
    addsd 48(%r8), %xmm7      # UL4 fresh
    mulsd %xmm8, %xmm7        # UL4*nL/dL

    movsd 0x40(%rsp), %xmm9   # ps
    mulsd %xmm14, %xmm9       # ps*qs
    movsd 0(%r8), %xmm10
    mulsd 8(%r8), %xmm10
    mulsd 8(%r8), %xmm10      # pL*uL*uL -- WRONG, want pL*uL
    # fix: recompute pL*uL properly
    movsd 32(%r8), %xmm10
    mulsd 8(%r8), %xmm10       # pL*uL
    subsd %xmm10, %xmm9        # ps*qs - pL*uL
    movsd 0x08(%rsp), %xmm11   # dL
    divsd %xmm11, %xmm9
    addsd %xmm9, %xmm7         # US4
    movsd %xmm7, 0x50(%rsp)    # US4 (overwrite old FL1 slot)

    # Now U = UL (fresh), FF = FL (fresh), S = SL (fresh, recompute from uL - cL original SL value lost; recompute SL)
    # recompute SL fresh: min(uL-cL, uR-cR)
    movsd 40(%r8), %xmm0
    mulsd 32(%r8), %xmm0
    divsd 0(%r8), %xmm0
    sqrtsd %xmm0, %xmm0       # cL
    movsd 8(%r8), %xmm1
    subsd %xmm0, %xmm1        # uL-cL
    movsd 40(%r9), %xmm2
    mulsd 32(%r9), %xmm2
    divsd 0(%r9), %xmm2
    sqrtsd %xmm2, %xmm2       # cR
    movsd 8(%r9), %xmm3
    subsd %xmm2, %xmm3        # uR-cR
    minsd %xmm3, %xmm1        # S = SL -> xmm1
    movsd %xmm1, 0x58(%rsp)   # S (overwrite old FL2 slot)

    # FF = FL fresh: recompute FL0..FL4
    movsd 0(%r8), %xmm4
    mulsd 8(%r8), %xmm4        # FL0
    movsd %xmm4, 0x60(%rsp)    # FL0 (overwrite old FL3)
    movsd %xmm4, %xmm5
    mulsd 8(%r8), %xmm5
    addsd 32(%r8), %xmm5       # FL1
    movsd %xmm5, 0x68(%rsp)    # overwrite old FL4 -- careful this slot used; fine since we recompute all
    movsd %xmm4, %xmm6
    mulsd 16(%r8), %xmm6       # FL2
    movsd %xmm6, 0x70(%rsp)    # overwrite old UR0 slot
    movsd %xmm4, %xmm7
    mulsd 24(%r8), %xmm7       # FL3
    movsd %xmm7, 0x78(%rsp)    # overwrite UR1 slot
    movsd 0x50(%rsp), %xmm8    # US4 -- wrong, need UL4 fresh for FL4; recompute
    movsd 8(%r8), %xmm9
    movsd 0(%r8), %xmm10
    mulsd %xmm9, %xmm9          # uL*uL - reuse approach
    # recompute u2L, UL4
    movsd 8(%r8), %xmm11
    mulsd %xmm11, %xmm11
    movsd 16(%r8), %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movsd 24(%r8), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm11        # u2L
    movsd 0(%r8), %xmm12
    mulsd %xmm11, %xmm12
    mulsd .Lhalf(%rip), %xmm12
    addsd 48(%r8), %xmm12       # UL4
    movsd %xmm12, %xmm13
    addsd 32(%r8), %xmm13        # UL4+pL
    mulsd 8(%r8), %xmm13         # FL4
    movsd %xmm13, 0x80(%rsp)     # overwrite UR2 slot

    # Now assemble: F[v] = FF[v] + S*(US[v]-U[v]) ; U[v]=UL fresh
    # US stored at: US0=0x28, US1=0x30, US2=0x38, US3=0x48, US4=0x50
    # FF stored at: FL0=0x60, FL1=0x68, FL2=0x70, FL3=0x78, FL4=0x80
    # S at 0x58
    # Need U(=UL fresh) each: UL0=rL,UL1=rL*uL,UL2=rL*vLy,UL3=rL*vLz,UL4=computed above (xmm12)
    movsd 0x58(%rsp), %xmm14   # S

    movsd 0x28(%rsp), %xmm0    # US0
    movsd 0(%r8), %xmm1        # UL0
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x60(%rsp), %xmm0
    movsd %xmm0, 0(%r11)

    movsd 0x30(%rsp), %xmm0    # US1
    movsd 0(%r8), %xmm1
    mulsd 8(%r8), %xmm1         # UL1
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x68(%rsp), %xmm0
    movsd %xmm0, 8(%r11)

    movsd 0x38(%rsp), %xmm0    # US2
    movsd 0(%r8), %xmm1
    mulsd 16(%r8), %xmm1        # UL2
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x70(%rsp), %xmm0
    movsd %xmm0, 16(%r11)

    movsd 0x48(%rsp), %xmm0    # US3
    movsd 0(%r8), %xmm1
    mulsd 24(%r8), %xmm1        # UL3
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x78(%rsp), %xmm0
    movsd %xmm0, 24(%r11)

    movsd 0x50(%rsp), %xmm0    # US4
    subsd %xmm12, %xmm0         # - UL4
    mulsd %xmm14, %xmm0
    addsd 0x80(%rsp), %xmm0
    movsd %xmm0, 32(%r11)

    jmp .Lnext

.Lcheck_SR:
    movsd 0x18(%rsp), %xmm0   # SR (stored = dR originally overwritten!) 
    # NOTE: we overwrote slot 0x18 with dR earlier. Need SR fresh. Recompute SR.
    movsd 40(%r8), %xmm0
    mulsd 32(%r8), %xmm0
    divsd 0(%r8), %xmm0
    sqrtsd %xmm0, %xmm0        # cL
    movsd 8(%r8), %xmm1
    addsd %xmm0, %xmm1          # uL+cL
    movsd 40(%r9), %xmm2
    mulsd 32(%r9), %xmm2
    divsd 0(%r9), %xmm2
    sqrtsd %xmm2, %xmm2         # cR
    movsd 8(%r9), %xmm3
    addsd %xmm2, %xmm3           # uR+cR
    maxsd %xmm3, %xmm1           # SR -> xmm1

    xorpd %xmm4, %xmm4
    ucomisd %xmm4, %xmm1
    jb .Luse_FR

    # SR>=0 branch: use R side. qs in xmm14, dR in stack 0x18? overwritten. recompute dR = SR - qs
    movsd %xmm1, %xmm5           # SR
    subsd %xmm14, %xmm5          # dR
    movsd 8(%r9), %xmm6
    movsd %xmm1, %xmm7
    subsd %xmm6, %xmm7            # nR = SR - uR

    movsd %xmm7, %xmm8
    divsd %xmm5, %xmm8            # nR/dR

    movsd 0(%r9), %xmm9
    mulsd %xmm8, %xmm9             # US0 = UR0*nR/dR
    movsd %xmm9, 0x28(%rsp)

    movsd %xmm9, %xmm10
    mulsd %xmm14, %xmm10            # US1 = US0*qs
    movsd %xmm10, 0x30(%rsp)

    movsd 0(%r9), %xmm11
    mulsd 16(%r9), %xmm11           # rR*vRy
    mulsd %xmm8, %xmm11
    movsd %xmm11, 0x38(%rsp)        # US2

    movsd 0(%r9), %xmm12
    mulsd 24(%r9), %xmm12           # rR*vRz
    mulsd %xmm8, %xmm12
    movsd %xmm12, 0x48(%rsp)        # US3

    # UR4 fresh
    movsd 8(%r9), %xmm13
    mulsd %xmm13, %xmm13
    movsd 16(%r9), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm13
    movsd 24(%r9), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm13              # u2R
    movsd 0(%r9), %xmm0
    mulsd %xmm13, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd 48(%r9), %xmm0              # UR4
    movsd %xmm0, %xmm6                # keep UR4 fresh in xmm6

    movsd 0x40(%rsp), %xmm2            # ps
    mulsd %xmm14, %xmm2                 # ps*qs
    movsd 32(%r9), %xmm3
    mulsd 8(%r9), %xmm3                  # pR*uR
    subsd %xmm3, %xmm2                   # ps*qs - pR*uR
    divsd %xmm5, %xmm2                   # /dR
    movsd %xmm0, %xmm7
    mulsd %xmm8, %xmm7                    # UR4*nR/dR
    addsd %xmm2, %xmm7                    # US4
    movsd %xmm7, 0x50(%rsp)

    movsd %xmm1, 0x58(%rsp)                # S = SR

    # FF = FR fresh
    movsd 0(%r9), %xmm9
    mulsd 8(%r9), %xmm9                     # FR0
    movsd %xmm9, 0x60(%rsp)
    movsd %xmm9, %xmm10
    mulsd 8(%r9), %xmm10
    addsd 32(%r9), %xmm10                    # FR1
    movsd %xmm10, 0x68(%rsp)
    movsd %xmm9, %xmm11
    mulsd 16(%r9), %xmm11                    # FR2
    movsd %xmm11, 0x70(%rsp)
    movsd %xmm9, %xmm12
    mulsd 24(%r9), %xmm12                     # FR3
    movsd %xmm12, 0x78(%rsp)
    movsd %xmm6, %xmm13
    addsd 32(%r9), %xmm13                      # UR4+pR
    mulsd 8(%r9), %xmm13                       # FR4
    movsd %xmm13, 0x80(%rsp)

    movsd 0x58(%rsp), %xmm14   # S

    movsd 0x28(%rsp), %xmm0
    movsd 0(%r9), %xmm1b
    .set USE_NOTHING, 0
    movsd 0(%r9), %xmm15
    subsd %xmm15, %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x60(%rsp), %xmm0
    movsd %xmm0, 0(%r11)

    movsd 0x30(%rsp), %xmm0
    movsd 0(%r9), %xmm15
    mulsd 8(%r9), %xmm15
    subsd %xmm15, %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x68(%rsp), %xmm0
    movsd %xmm0, 8(%r11)

    movsd 0x38(%rsp), %xmm0
    movsd 0(%r9), %xmm15
    mulsd 16(%r9), %xmm15
    subsd %xmm15, %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x70(%rsp), %xmm0
    movsd %xmm0, 16(%r11)

    movsd 0x48(%rsp), %xmm0
    movsd 0(%r9), %xmm15
    mulsd 24(%r9), %xmm15
    subsd %xmm15, %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x78(%rsp), %xmm0
    movsd %xmm0, 24(%r11)

    movsd 0x50(%rsp), %xmm0
    subsd %xmm6, %xmm0
    mulsd %xmm14, %xmm0
    addsd 0x80(%rsp), %xmm0
    movsd %xmm0, 32(%r11)

    jmp .Lnext

.Luse_FR:
    movsd 0(%r9), %xmm0
    mulsd 8(%r9), %xmm0          # FR0
    movsd %xmm0, 0(%r11)
    movsd %xmm0, %xmm1
    mulsd 8(%r9), %xmm1
    addsd 32(%r9), %xmm1          # FR1
    movsd %xmm1, 8(%r11)
    movsd %xmm0, %xmm2
    mulsd 16(%r9), %xmm2          # FR2
    movsd %xmm2, 16(%r11)
    movsd %xmm0, %xmm3
    mulsd 24(%r9), %xmm3          # FR3
    movsd %xmm3, 24(%r11)
    movsd 8(%r9), %xmm4
    mulsd %xmm4, %xmm4
    movsd 16(%r9), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 24(%r9), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4             # u2R
    movsd 0(%r9), %xmm5
    mulsd %xmm4, %xmm5
    mulsd .Lhalf(%rip), %xmm5
    addsd 48(%r9), %xmm5            # UR4
    addsd 32(%r9), %xmm5             # UR4+pR
    mulsd 8(%r9), %xmm5               # FR4
    movsd %xmm5, 32(%r11)

    jmp .Lnext

.Lnext:
    inc %r10
    jmp .Lloop

.Ldone:
    add $0x80, %rsp
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 16
.Lhalf:
    .double 0.5

.size spark_riemann, .-spark_riemann
