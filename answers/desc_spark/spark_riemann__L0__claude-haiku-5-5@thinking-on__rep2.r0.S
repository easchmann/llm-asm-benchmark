# spark_riemann: x86-64 SysV implementation (GNU as, AT&T syntax)
# Scalar SSE2 only. No calls, no FMA, and no AVX-512.
# Arithmetic follows the C evaluation order, so results should match
# a build with -ffp-contract=off.

    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Stack frame layout (offsets from rsp, 328 bytes)
#   UL: 0..32    UR: 40..72    FL: 80..112    FR: 120..152    US: 160..192
#   rL 200  uL 208  pL 216  rR 224  uR 232  pR 240  SL 248  SR 256
#   qs 264  ps 272  S(unused) 280  nL 288  dL 296  nR 304  dR 312

spark_riemann:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $328, %rsp

    movq %rdi, %rbx            # n
    movq %rsi, %r12            # qm
    movq %rdx, %r13            # qp
    movq %rcx, %r14            # shock
    movq %r9,  %r15            # flux
    # r8 = hybrid (not modified)
    movapd %xmm0, %xmm15      # tiny
    xorpd %xmm14, %xmm14      # 0.0

    xorl %ebp, %ebp            # f = 0
.Lface:
    cmpq %rbx, %rbp
    jg .Lexit

    movq %rbp, %rax
    imulq $56, %rax, %rax
    leaq (%r13,%rax), %r10     # L = qp + 7*f
    leaq 56(%r12,%rax), %r11   # R = qm + 7*(f+1)
    movq %rbp, %rax
    imulq $40, %rax, %rax
    leaq (%r15,%rax), %rdx     # F = flux + 5*f

    movsd 0(%r10), %xmm0       # rL
    movsd 8(%r10), %xmm1       # uL
    movsd 32(%r10), %xmm2      # pL
    movsd 0(%r11), %xmm3       # rR
    movsd 8(%r11), %xmm4       # uR
    movsd 32(%r11), %xmm5      # pR

    # tiny check: (x < tiny && x > 0) for rL, rR, pL, pR
    ucomisd %xmm15, %xmm0
    jae 1f
    ucomisd %xmm14, %xmm0
    ja .Lzero
1:
    ucomisd %xmm15, %xmm3
    jae 2f
    ucomisd %xmm14, %xmm3
    ja .Lzero
2:
    ucomisd %xmm15, %xmm2
    jae 3f
    ucomisd %xmm14, %xmm2
    ja .Lzero
3:
    ucomisd %xmm15, %xmm5
    jae 4f
    ucomisd %xmm14, %xmm5
    ja .Lzero
4:

    # cL = sqrt(gammaL*pL/rL) -> xmm6
    movsd 40(%r10), %xmm6
    mulsd %xmm2, %xmm6
    divsd %xmm0, %xmm6
    sqrtsd %xmm6, %xmm6
    # cR = sqrt(gammaR*pR/rR) -> xmm7
    movsd 40(%r11), %xmm7
    mulsd %xmm5, %xmm7
    divsd %xmm3, %xmm7
    sqrtsd %xmm7, %xmm7

    # SL = min(uL-cL, uR-cR) -> xmm8
    movapd %xmm1, %xmm8
    subsd %xmm6, %xmm8
    movapd %xmm4, %xmm9
    subsd %xmm7, %xmm9
    minsd %xmm9, %xmm8
    # SR = max(uL+cL, uR+cR) -> xmm10
    movapd %xmm1, %xmm10
    addsd %xmm6, %xmm10
    movapd %xmm4, %xmm11
    addsd %xmm7, %xmm11
    maxsd %xmm11, %xmm10

    movsd %xmm0, 200(%rsp)
    movsd %xmm1, 208(%rsp)
    movsd %xmm2, 216(%rsp)
    movsd %xmm3, 224(%rsp)
    movsd %xmm4, 232(%rsp)
    movsd %xmm5, 240(%rsp)
    movsd %xmm8, 248(%rsp)     # SL
    movsd %xmm10, 256(%rsp)    # SR

    # ---- Left state: UL[0..4], FL[0..4] ----
    movsd 16(%r10), %xmm12     # vL
    movsd 24(%r10), %xmm13     # wL
    movapd %xmm1, %xmm9
    mulsd %xmm1, %xmm9         # uL*uL
    movapd %xmm12, %xmm10
    mulsd %xmm12, %xmm10       # vL*vL
    addsd %xmm10, %xmm9
    movapd %xmm13, %xmm10
    mulsd %xmm13, %xmm10       # wL*wL
    addsd %xmm10, %xmm9        # u2L
    movsd .Lhalf(%rip), %xmm10
    mulsd %xmm0, %xmm10        # 0.5*rL
    mulsd %xmm9, %xmm10        # *u2L
    addsd 48(%r10), %xmm10     # + RHOE_L  -> UL[4]

    movsd %xmm0, 0(%rsp)       # UL[0]
    movapd %xmm0, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm11, 8(%rsp)      # UL[1]
    movapd %xmm0, %xmm11
    mulsd %xmm12, %xmm11
    movsd %xmm11, 16(%rsp)     # UL[2]
    movapd %xmm0, %xmm11
    mulsd %xmm13, %xmm11
    movsd %xmm11, 24(%rsp)     # UL[3]
    movsd %xmm10, 32(%rsp)     # UL[4]

    movapd %xmm0, %xmm11
    mulsd %xmm1, %xmm11        # FL[0] = rL*uL
    movsd %xmm11, 80(%rsp)
    movapd %xmm11, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm2, %xmm9         # FL[1] = FL0*uL + pL
    movsd %xmm9, 88(%rsp)
    movapd %xmm11, %xmm9
    mulsd %xmm12, %xmm9        # FL[2] = FL0*vL
    movsd %xmm9, 96(%rsp)
    movapd %xmm11, %xmm9
    mulsd %xmm13, %xmm9        # FL[3] = FL0*wL
    movsd %xmm9, 104(%rsp)
    movapd %xmm10, %xmm9
    addsd %xmm2, %xmm9
    mulsd %xmm1, %xmm9         # FL[4] = (UL4+pL)*uL
    movsd %xmm9, 112(%rsp)

    # ---- Right state: UR[0..4], FR[0..4] ----
    movsd 16(%r11), %xmm12     # vR
    movsd 24(%r11), %xmm13     # wR
    movapd %xmm4, %xmm9
    mulsd %xmm4, %xmm9         # uR*uR
    movapd %xmm12, %xmm10
    mulsd %xmm12, %xmm10
    addsd %xmm10, %xmm9
    movapd %xmm13, %xmm10
    mulsd %xmm13, %xmm10
    addsd %xmm10, %xmm9        # u2R
    movsd .Lhalf(%rip), %xmm10
    mulsd %xmm3, %xmm10        # 0.5*rR
    mulsd %xmm9, %xmm10
    addsd 48(%r11), %xmm10     # UR[4]

    movsd %xmm3, 40(%rsp)      # UR[0]
    movapd %xmm3, %xmm11
    mulsd %xmm4, %xmm11
    movsd %xmm11, 48(%rsp)     # UR[1]
    movapd %xmm3, %xmm11
    mulsd %xmm12, %xmm11
    movsd %xmm11, 56(%rsp)     # UR[2]
    movapd %xmm3, %xmm11
    mulsd %xmm13, %xmm11
    movsd %xmm11, 64(%rsp)     # UR[3]
    movsd %xmm10, 72(%rsp)     # UR[4]

    movapd %xmm3, %xmm11
    mulsd %xmm4, %xmm11        # FR[0] = rR*uR
    movsd %xmm11, 120(%rsp)
    movapd %xmm11, %xmm9
    mulsd %xmm4, %xmm9
    addsd %xmm5, %xmm9         # FR[1]
    movsd %xmm9, 128(%rsp)
    movapd %xmm11, %xmm9
    mulsd %xmm12, %xmm9        # FR[2]
    movsd %xmm9, 136(%rsp)
    movapd %xmm11, %xmm9
    mulsd %xmm13, %xmm9        # FR[3]
    movsd %xmm9, 144(%rsp)
    movapd %xmm10, %xmm9
    addsd %xmm5, %xmm9
    mulsd %xmm4, %xmm9         # FR[4]
    movsd %xmm9, 152(%rsp)

    # ---- Hybrid shock handling ----
    testq %r8, %r8
    jz .Lnohyb
    movq (%r14,%rbp,8), %rax
    testq %rax, %rax
    jnz .Lhyb
    movq 8(%r14,%rbp,8), %rax
    testq %rax, %rax
    jnz .Lhyb

.Lnohyb:
    movsd 248(%rsp), %xmm8     # SL
    ucomisd %xmm14, %xmm8
    jae .Lcopyl                # SL >= 0 -> F = FL

    # ---- Contact speed qs ----
    movsd 224(%rsp), %xmm3     # rR
    movsd 232(%rsp), %xmm4     # uR
    movsd 240(%rsp), %xmm5     # pR
    movsd 200(%rsp), %xmm0     # rL
    movsd 208(%rsp), %xmm1     # uL
    movsd 216(%rsp), %xmm2     # pL
    movsd 256(%rsp), %xmm10    # SR

    movapd %xmm10, %xmm11
    subsd %xmm4, %xmm11        # a1 = SR - uR  (= nR)
    movapd %xmm8, %xmm12
    subsd %xmm1, %xmm12        # b1 = SL - uL  (= nL)
    movapd %xmm3, %xmm6
    mulsd %xmm4, %xmm6         # rR*uR
    mulsd %xmm11, %xmm6        # A = rR*uR*(SR-uR)
    movapd %xmm0, %xmm7
    mulsd %xmm1, %xmm7         # rL*uL
    mulsd %xmm12, %xmm7        # B = rL*uL*(SL-uL)
    subsd %xmm7, %xmm6         # A - B
    addsd %xmm2, %xmm6         # + pL
    subsd %xmm5, %xmm6         # - pR   -> numerator
    movapd %xmm3, %xmm9
    mulsd %xmm11, %xmm9        # rR*(SR-uR)
    movapd %xmm0, %xmm13
    mulsd %xmm12, %xmm13       # rL*(SL-uL)
    subsd %xmm13, %xmm9        # denominator
    divsd %xmm9, %xmm6         # qs -> xmm6

    movapd %xmm8, %xmm13
    subsd %xmm6, %xmm13        # dL = SL - qs
    movapd %xmm6, %xmm7
    subsd %xmm1, %xmm7         # qs - uL
    movapd %xmm0, %xmm9
    mulsd %xmm12, %xmm9        # rL*nL
    mulsd %xmm7, %xmm9
    addsd %xmm2, %xmm9         # ps
    movapd %xmm10, %xmm7
    subsd %xmm6, %xmm7         # dR = SR - qs

    movsd %xmm6, 264(%rsp)     # qs
    movsd %xmm9, 272(%rsp)     # ps
    movsd %xmm12, 288(%rsp)    # nL
    movsd %xmm13, 296(%rsp)    # dL
    movsd %xmm11, 304(%rsp)    # nR
    movsd %xmm7, 312(%rsp)     # dR

    ucomisd %xmm14, %xmm6
    jae .Lqs_L                 # qs >= 0
    ucomisd %xmm14, %xmm10
    jae .Lqs_R                 # SR >= 0
    leaq 120(%rsp), %rsi       # F = FR
    jmp .Lcopy5

# ---- qs >= 0 : left star state ----
.Lqs_L:
    movsd 288(%rsp), %xmm11    # nL
    movsd 296(%rsp), %xmm12    # dL
    movsd 264(%rsp), %xmm6     # qs
    movsd 0(%rsp), %xmm0       # UL[0]
    mulsd %xmm11, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 160(%rsp)     # US[0]
    movapd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, 168(%rsp)     # US[1]
    movsd 16(%rsp), %xmm2      # UL[2]
    mulsd %xmm11, %xmm2
    divsd %xmm12, %xmm2
    movsd %xmm2, 176(%rsp)     # US[2]
    movsd 24(%rsp), %xmm3      # UL[3]
    mulsd %xmm11, %xmm3
    divsd %xmm12, %xmm3
    movsd %xmm3, 184(%rsp)     # US[3]
    movsd 32(%rsp), %xmm4      # UL[4]
    mulsd %xmm11, %xmm4
    divsd %xmm12, %xmm4
    movsd 272(%rsp), %xmm5     # ps
    mulsd %xmm6, %xmm5         # ps*qs
    movsd 216(%rsp), %xmm7     # pL
    mulsd 208(%rsp), %xmm7     # pL*uL
    subsd %xmm7, %xmm5
    divsd %xmm12, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, 192(%rsp)     # US[4]
    leaq 0(%rsp), %rsi         # U = UL
    leaq 80(%rsp), %rdi        # FF = FL
    movsd 248(%rsp), %xmm7     # S = SL
    jmp .Lfinal

# ---- qs < 0, SR >= 0 : right star state ----
.Lqs_R:
    movsd 304(%rsp), %xmm11    # nR
    movsd 312(%rsp), %xmm12    # dR
    movsd 264(%rsp), %xmm6     # qs
    movsd 40(%rsp), %xmm0      # UR[0]
    mulsd %xmm11, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 160(%rsp)     # US[0]
    movapd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, 168(%rsp)     # US[1]
    movsd 56(%rsp), %xmm2      # UR[2]
    mulsd %xmm11, %xmm2
    divsd %xmm12, %xmm2
    movsd %xmm2, 176(%rsp)     # US[2]
    movsd 64(%rsp), %xmm3      # UR[3]
    mulsd %xmm11, %xmm3
    divsd %xmm12, %xmm3
    movsd %xmm3, 184(%rsp)     # US[3]
    movsd 72(%rsp), %xmm4      # UR[4]
    mulsd %xmm11, %xmm4
    divsd %xmm12, %xmm4
    movsd 272(%rsp), %xmm5     # ps
    mulsd %xmm6, %xmm5         # ps*qs
    movsd 240(%rsp), %xmm7     # pR
    mulsd 232(%rsp), %xmm7     # pR*uR
    subsd %xmm7, %xmm5
    divsd %xmm12, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, 192(%rsp)     # US[4]
    leaq 40(%rsp), %rsi        # U = UR
    leaq 120(%rsp), %rdi       # FF = FR
    movsd 256(%rsp), %xmm7     # S = SR
    jmp .Lfinal

# ---- Final: F[v] = FF[v] + S*(US[v]-U[v]) ----
# rsi = U base, rdi = FF base, xmm7 = S, rdx = F
.Lfinal:
    xorl %ecx, %ecx
3:
    movsd 160(%rsp,%rcx,8), %xmm0
    subsd (%rsi,%rcx,8), %xmm0
    mulsd %xmm7, %xmm0
    addsd (%rdi,%rcx,8), %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl 3b
    jmp .Lnext

# ---- Hybrid shock branch ----
.Lhyb:
    movsd 248(%rsp), %xmm8     # SL
    movsd 256(%rsp), %xmm10    # SR
    ucomisd %xmm14, %xmm8
    ja .Lhyb_L                 # SL > 0
    ucomisd %xmm14, %xmm10
    jb .Lhyb_R                 # SR < 0
    # middle: (SR*FL - SL*FR + (SR*SL)*(UR-UL)) / (SR-SL)
    movapd %xmm10, %xmm12
    subsd %xmm8, %xmm12        # denom = SR - SL
    movapd %xmm10, %xmm13
    mulsd %xmm8, %xmm13        # SR*SL
    xorl %ecx, %ecx
2:
    movsd 80(%rsp,%rcx,8), %xmm0   # FL[v]
    mulsd %xmm10, %xmm0            # SR*FL
    movsd 120(%rsp,%rcx,8), %xmm1  # FR[v]
    mulsd %xmm8, %xmm1             # SL*FR
    subsd %xmm1, %xmm0
    movsd 40(%rsp,%rcx,8), %xmm2   # UR[v]
    subsd 0(%rsp,%rcx,8), %xmm2    # UR - UL
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl 2b
    jmp .Lnext
.Lhyb_L:
    leaq 80(%rsp), %rsi        # F = FL
    jmp .Lcopy5
.Lhyb_R:
    leaq 120(%rsp), %rsi       # F = FR
    jmp .Lcopy5

# ---- Copy helpers ----
.Lcopyl:
    leaq 80(%rsp), %rsi        # F = FL
    jmp .Lcopy5

# rsi = source (5 doubles), rdx = destination
.Lcopy5:
    xorl %ecx, %ecx
5:
    movq (%rsi,%rcx,8), %rax
    movq %rax, (%rdx,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl 5b
    jmp .Lnext

# Tiny-state branch: F = 0
.Lzero:
    xorl %ecx, %ecx
4:
    movsd %xmm14, (%rdx,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl 4b
    # fall through

.Lnext:
    incq %rbp
    jmp .Lface

.Lexit:
    addq $328, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
