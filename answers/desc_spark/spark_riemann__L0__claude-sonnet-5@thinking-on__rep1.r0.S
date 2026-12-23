# spark_riemann: HLL/HLLC Riemann solver with optional hybrid (HLL) shock blending
# AT&T syntax, x86-64 SysV ABI, SSE2 only.

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    # args: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, r9=flux, xmm0=tiny
    push %rbx
    push %r12
    push %r13
    push %r15
    sub  $224, %rsp

    movapd %xmm0, %xmm15      # tiny  (persisted)
    xorpd  %xmm14, %xmm14     # 0.0   (persisted)

    mov %rdi, %r15             # n (loop bound, persisted)
    xor %r10, %r10             # f = 0

.Lloop_start:
    cmp %r15, %r10
    jg  .Lloop_end

    # L = qp + f*56 ; R = qm + (f+1)*56 ; F = flux + f*40
    mov  %r10, %rax
    imul $56, %rax
    lea  (%rdx,%rax,1), %r11
    lea  56(%rsi,%rax,1), %r12

    mov  %r10, %rbx
    imul $40, %rbx
    lea  (%r9,%rbx,1), %r13

    movsd 0(%r11), %xmm0      # rL
    movsd 0(%r12), %xmm1      # rR
    movsd 32(%r11), %xmm2     # pL
    movsd 32(%r12), %xmm3     # pR

    ucomisd %xmm15, %xmm0
    jae .Lcheck_rR
    ucomisd %xmm14, %xmm0
    jbe .Lcheck_rR
    jmp .Lzero_flux
.Lcheck_rR:
    ucomisd %xmm15, %xmm1
    jae .Lcheck_pL
    ucomisd %xmm14, %xmm1
    jbe .Lcheck_pL
    jmp .Lzero_flux
.Lcheck_pL:
    ucomisd %xmm15, %xmm2
    jae .Lcheck_pR
    ucomisd %xmm14, %xmm2
    jbe .Lcheck_pR
    jmp .Lzero_flux
.Lcheck_pR:
    ucomisd %xmm15, %xmm3
    jae .Ltiny_ok
    ucomisd %xmm14, %xmm3
    jbe .Ltiny_ok
    jmp .Lzero_flux

.Ltiny_ok:
    # cL = sqrt(gammaL*pL/rL)
    movsd 40(%r11), %xmm0
    movsd 32(%r11), %xmm1
    mulsd %xmm1, %xmm0
    movsd 0(%r11), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0        # cL

    # cR = sqrt(gammaR*pR/rR)
    movsd 40(%r12), %xmm1
    movsd 32(%r12), %xmm2
    mulsd %xmm2, %xmm1
    movsd 0(%r12), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1        # cR

    movsd 8(%r11), %xmm2
    subsd %xmm0, %xmm2          # uL-cL
    movsd 8(%r12), %xmm3
    subsd %xmm1, %xmm3          # uR-cR
    minsd %xmm3, %xmm2
    movapd %xmm2, %xmm8        # SL

    movsd 8(%r11), %xmm4
    addsd %xmm0, %xmm4          # uL+cL
    movsd 8(%r12), %xmm5
    addsd %xmm1, %xmm5          # uR+cR
    maxsd %xmm5, %xmm4
    movapd %xmm4, %xmm9        # SR

    # ---- build UL/FL ----
    movsd 0(%r11), %xmm0
    movsd 8(%r11), %xmm1
    movsd 16(%r11), %xmm2
    movsd 24(%r11), %xmm3

    movsd %xmm0, 0(%rsp)        # UL0

    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 8(%rsp)        # UL1

    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm4, 16(%rsp)       # UL2

    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, 24(%rsp)       # UL3

    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5           # u2L

    mulsd %xmm0, %xmm5
    mulsd .LC_half(%rip), %xmm5
    movsd 48(%r11), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 32(%rsp)        # UL4

    movsd 8(%rsp), %xmm0         # FL0
    movsd %xmm0, 80(%rsp)

    movsd 8(%r11), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd 32(%r11), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 88(%rsp)        # FL1

    movsd %xmm0, %xmm2
    mulsd 16(%r11), %xmm2
    movsd %xmm2, 96(%rsp)        # FL2

    movsd %xmm0, %xmm2
    mulsd 24(%r11), %xmm2
    movsd %xmm2, 104(%rsp)       # FL3

    movsd 32(%rsp), %xmm2
    addsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 112(%rsp)       # FL4

    # ---- build UR/FR ----
    movsd 0(%r12), %xmm0
    movsd 8(%r12), %xmm1
    movsd 16(%r12), %xmm2
    movsd 24(%r12), %xmm3

    movsd %xmm0, 40(%rsp)        # UR0

    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 48(%rsp)        # UR1

    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm4, 56(%rsp)        # UR2

    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, 64(%rsp)        # UR3

    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5           # u2R

    mulsd %xmm0, %xmm5
    mulsd .LC_half(%rip), %xmm5
    movsd 48(%r12), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 72(%rsp)        # UR4

    movsd 48(%rsp), %xmm0        # FR0
    movsd %xmm0, 120(%rsp)

    movsd 8(%r12), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd 32(%r12), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 128(%rsp)       # FR1

    movsd %xmm0, %xmm2
    mulsd 16(%r12), %xmm2
    movsd %xmm2, 136(%rsp)       # FR2

    movsd %xmm0, %xmm2
    mulsd 24(%r12), %xmm2
    movsd %xmm2, 144(%rsp)       # FR3

    movsd 72(%rsp), %xmm2
    addsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 152(%rsp)       # FR4

    # ---- hybrid/shock check ----
    test %r8, %r8
    jz .Lno_hybrid_shock
    mov (%rcx,%r10,8), %rax
    or  8(%rcx,%r10,8), %rax
    jz .Lno_hybrid_shock

    ucomisd %xmm14, %xmm8        # SL vs 0
    ja .Lhyb_use_FL
    ucomisd %xmm14, %xmm9        # SR vs 0
    jb .Lhyb_use_FR

    # HLL blend
    movsd %xmm9, %xmm10
    subsd %xmm8, %xmm10           # denom = SR-SL
    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11            # SR*SL

    movsd 80(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 120(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 40(%rsp), %xmm2
    subsd 0(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 0(%r13)

    movsd 88(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 128(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 48(%rsp), %xmm2
    subsd 8(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 8(%r13)

    movsd 96(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 136(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm2
    subsd 16(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 16(%r13)

    movsd 104(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 64(%rsp), %xmm2
    subsd 24(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 24(%r13)

    movsd 112(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 152(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm2
    subsd 32(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 32(%r13)

    jmp .Lnext_f

.Lhyb_use_FL:
    mov $80, %eax
    jmp .Lcopy_to_F
.Lhyb_use_FR:
    mov $120, %eax
    jmp .Lcopy_to_F

.Lno_hybrid_shock:
    ucomisd %xmm14, %xmm8         # SL vs 0
    jae .Lplain_use_FL

    # SL < 0 : compute qs, ps
    movsd 0(%r12), %xmm0          # rR
    movsd 8(%r12), %xmm1          # uR
    movsd %xmm9, %xmm2
    subsd %xmm1, %xmm2              # nR = SR-uR

    movsd 0(%r11), %xmm3          # rL
    movsd 8(%r11), %xmm4          # uL
    movsd %xmm8, %xmm5
    subsd %xmm4, %xmm5              # nL = SL-uL

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6               # rR*uR*nR

    movsd %xmm3, %xmm7
    mulsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7                # rL*uL*nL

    subsd %xmm7, %xmm6

    movsd 32(%r11), %xmm12         # pL
    movsd 32(%r12), %xmm13         # pR
    addsd %xmm12, %xmm6
    subsd %xmm13, %xmm6              # numerator

    movsd %xmm0, %xmm10
    mulsd %xmm2, %xmm10               # rR*nR
    movsd %xmm3, %xmm11
    mulsd %xmm5, %xmm11               # rL*nL
    subsd %xmm11, %xmm10              # denom

    divsd %xmm10, %xmm6               # qs
    movsd %xmm6, 160(%rsp)

    movsd %xmm6, %xmm7
    subsd %xmm4, %xmm7                 # qs-uL
    mulsd %xmm5, %xmm7                  # nL*(qs-uL)
    mulsd %xmm3, %xmm7                  # rL*nL*(qs-uL)
    addsd %xmm12, %xmm7                 # +pL = ps
    movsd %xmm7, 168(%rsp)

    ucomisd %xmm14, %xmm6
    jae .Lqs_ge_0
    ucomisd %xmm14, %xmm9
    jae .Lsr_ge_0
    mov $120, %eax
    jmp .Lcopy_to_F

.Lplain_use_FL:
    mov $80, %eax
    jmp .Lcopy_to_F

.Lqs_ge_0:
    movsd 160(%rsp), %xmm11         # qs
    movsd 168(%rsp), %xmm12         # ps
    movsd 8(%r11), %xmm1            # uL
    movsd %xmm8, %xmm2
    subsd %xmm1, %xmm2                # nL = SL-uL
    movsd %xmm8, %xmm3
    subsd %xmm11, %xmm3               # dL = SL-qs
    movsd %xmm2, %xmm4
    divsd %xmm3, %xmm4                 # ratio = nL/dL

    movsd 0(%rsp), %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 176(%rsp)            # US0

    movsd %xmm5, %xmm6
    mulsd %xmm11, %xmm6
    movsd %xmm6, 184(%rsp)            # US1

    movsd 16(%rsp), %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 192(%rsp)            # US2

    movsd 24(%rsp), %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 200(%rsp)            # US3

    movsd 32(%rsp), %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm12, %xmm6
    mulsd %xmm11, %xmm6
    movsd 32(%r11), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 208(%rsp)            # US4

    movsd 176(%rsp), %xmm0
    subsd 0(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    addsd 80(%rsp), %xmm0
    movsd %xmm0, 0(%r13)

    movsd 184(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 8(%r13)

    movsd 192(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 16(%r13)

    movsd 200(%rsp), %xmm0
    subsd 24(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 24(%r13)

    movsd 208(%rsp), %xmm0
    subsd 32(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    addsd 112(%rsp), %xmm0
    movsd %xmm0, 32(%r13)

    jmp .Lnext_f

.Lsr_ge_0:
    movsd 160(%rsp), %xmm11         # qs
    movsd 168(%rsp), %xmm12         # ps
    movsd 8(%r12), %xmm1            # uR
    movsd %xmm9, %xmm2
    subsd %xmm1, %xmm2                # nR = SR-uR
    movsd %xmm9, %xmm3
    subsd %xmm11, %xmm3               # dR = SR-qs
    movsd %xmm2, %xmm4
    divsd %xmm3, %xmm4                 # ratio = nR/dR

    movsd 40(%rsp), %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 176(%rsp)            # US0

    movsd %xmm5, %xmm6
    mulsd %xmm11, %xmm6
    movsd %xmm6, 184(%rsp)            # US1

    movsd 56(%rsp), %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 192(%rsp)            # US2

    movsd 64(%rsp), %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 200(%rsp)            # US3

    movsd 72(%rsp), %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm12, %xmm6
    mulsd %xmm11, %xmm6
    movsd 32(%r12), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 208(%rsp)            # US4

    movsd 176(%rsp), %xmm0
    subsd 40(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd 120(%rsp), %xmm0
    movsd %xmm0, 0(%r13)

    movsd 184(%rsp), %xmm0
    subsd 48(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd 128(%rsp), %xmm0
    movsd %xmm0, 8(%r13)

    movsd 192(%rsp), %xmm0
    subsd 56(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd 136(%rsp), %xmm0
    movsd %xmm0, 16(%r13)

    movsd 200(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd 144(%rsp), %xmm0
    movsd %xmm0, 24(%r13)

    movsd 208(%rsp), %xmm0
    subsd 72(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd 152(%rsp), %xmm0
    movsd %xmm0, 32(%r13)

    jmp .Lnext_f

.Lcopy_to_F:
    movsd (%rsp,%rax,1), %xmm0
    movsd %xmm0, 0(%r13)
    movsd 8(%rsp,%rax,1), %xmm0
    movsd %xmm0, 8(%r13)
    movsd 16(%rsp,%rax,1), %xmm0
    movsd %xmm0, 16(%r13)
    movsd 24(%rsp,%rax,1), %xmm0
    movsd %xmm0, 24(%r13)
    movsd 32(%rsp,%rax,1), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext_f

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r13)
    movsd %xmm0, 8(%r13)
    movsd %xmm0, 16(%r13)
    movsd %xmm0, 24(%r13)
    movsd %xmm0, 32(%r13)
    jmp .Lnext_f

.Lnext_f:
    inc %r10
    jmp .Lloop_start

.Lloop_end:
    add $224, %rsp
    pop %r15
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size spark_riemann, . - spark_riemann
