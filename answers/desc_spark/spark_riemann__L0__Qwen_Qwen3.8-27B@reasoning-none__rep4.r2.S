    .file   "spark_riemann.S"
    .globl  spark_riemann
    .type   spark_riemann, @function
    .text

spark_riemann:
    # System V x86-64 calling convention:
    # 1: %rdi = n
    # 2: %rsi = qm
    # 3: %rdx = qp
    # 4: %rcx = shock
    # 5: %r8  = hybrid
    # 6: %xmm0 = tiny
    # 7: %r9  = flux

    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    subq    $640, %rsp

    # Save arguments
    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # qm
    movq    %rdx, %r14    # qp
    movq    %rcx, %r15    # shock
    movq    %r8, %rax     # hybrid
    movq    %r9, %rbx     # flux

    # Save tiny to stack
    movsd   %xmm0, 624(%rsp)  # tiny at stack[624]

    # Loop variable f
    movq    $0, %r10         # f = 0

.L100:                      # loop: f from 0 to n
    # Check if f > n
    cmpq    %r12, %r10
    jg      .L200           # if f > n, done

    # Compute L = qp + 7*f, R = qm + 7*(f+1)
    # 7 * f
    movq    %r10, %r11
    leaq    (%r10, %r10*2), %r11   # 3*f
    leaq    (%r11, %r11*2), %r11   # 6*f
    addq    %r10, %r11             # 7*f

    # L = qp + 7*f
    leaq    (%r14, %r11*8), %rax   # L in %rax

    # R = qm + 7*(f+1)
    leaq    1(%r10), %r11
    leaq    (%r11, %r11*2), %r11   # 3*(f+1)
    leaq    (%r11, %r11*2), %r11   # 6*(f+1)
    addq    %r11, %r11             # 7*(f+1)
    leaq    (%r13, %r11*8), %r8    # R in %r8

    # F = flux + 5*f
    movq    %r10, %r11
    leaq    (%r10, %r10*2), %r11   # 3*f
    leaq    (%r11, %r10*2), %r11   # 5*f
    leaq    (%rbx, %r11*8), %r11   # F in %r11

    # Store pointers on stack
    movq    %rax, 0(%rsp)          # L
    movq    %r8, 8(%rsp)           # R
    movq    %r11, 16(%rsp)         # F

    # Load L values
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    movsd   24(%rax), %xmm3
    movsd   32(%rax), %xmm4
    movsd   40(%rax), %xmm5
    movsd   48(%rax), %xmm6

    # Load R values
    movsd   (%r8), %xmm7
    movsd   8(%r8), %xmm8
    movsd   16(%r8), %xmm9
    movsd   24(%r8), %xmm10
    movsd   32(%r8), %xmm11
    movsd   40(%r8), %xmm12
    movsd   48(%r8), %xmm13

    # Check tiny conditions
    movsd   624(%rsp), %xmm14      # tiny in %xmm14
    xorpd   %xmm15, %xmm15         # zero in %xmm15

    # rL > 0 and rL < tiny
    ucomisd %xmm15, %xmm0
    jbe     .L220
    ucomisd %xmm14, %xmm0
    jae     .L220
    jmp     .L240

.L220:
    # rR > 0 and rR < tiny
    ucomisd %xmm15, %xmm7
    jbe     .L230
    ucomisd %xmm14, %xmm7
    jae     .L230
    jmp     .L240

.L230:
    # pL > 0 and pL < tiny
    ucomisd %xmm15, %xmm4
    jbe     .L235
    ucomisd %xmm14, %xmm4
    jae     .L235
    jmp     .L240

.L235:
    # pR > 0 and pR < tiny
    ucomisd %xmm15, %xmm11
    jbe     .L236
    ucomisd %xmm14, %xmm11
    jae     .L236
    jmp     .L240

.L236:
    # Normal path
    # cL = sqrt(gL * pL / rL)
    movsd   %xmm5, %xmm0
    mulsd   %xmm4, %xmm0
    divsd   %xmm0, %xmm0
    divsd   %xmm0, %xmm0
    sqrtsd  %xmm0, %xmm0
    movapd  %xmm0, 152(%rsp)       # cL

    # cR = sqrt(gR * pR / rR)
    movsd   %xmm12, %xmm0
    mulsd   %xmm11, %xmm0
    divsd   %xmm7, %xmm0
    sqrtsd  %xmm0, %xmm0
    movapd  %xmm0, 160(%rsp)       # cR

    # SL = min(uL - cL, uR - cR)
    movsd   %xmm1, %xmm0
    subsd   152(%rsp), %xmm0
    movsd   %xmm8, %xmm1
    subsd   160(%rsp), %xmm1
    minsd   %xmm0, %xmm1
    movapd  %xmm1, 168(%rsp)       # SL

    # SR = max(uL + cL, uR + cR)
    movsd   %xmm1, %xmm0
    addsd   152(%rsp), %xmm0
    movsd   %xmm8, %xmm1
    addsd   160(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movapd  %xmm1, 176(%rsp)       # SR

    # u2L = uL^2 + vLy^2 + vLz^2
    movsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    movapd  %xmm0, 184(%rsp)
    movsd   %xmm2, %xmm0
    mulsd   %xmm0, %xmm0
    addsd   184(%rsp), %xmm0
    movsd   %xmm3, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, 184(%rsp)       # u2L

    # u2R = uR^2 + vRy^2 + vRz^2
    movsd   %xmm8, %xmm0
    mulsd   %xmm0, %xmm0
    movapd  %xmm0, 192(%rsp)
    movsd   %xmm9, %xmm0
    mulsd   %xmm0, %xmm0
    addsd   192(%rsp), %xmm0
    movsd   %xmm10, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, 192(%rsp)       # u2R

    # UL[0] = rL
    movsd   %xmm0, 200(%rsp)
    # UL[1] = rL * uL
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm1
    movapd  %xmm1, 208(%rsp)
    # UL[2] = rL * vLy
    movsd   %xmm0, %xmm1
    mulsd   %xmm2, %xmm1
    movapd  %xmm1, 216(%rsp)
    # UL[3] = rL * vLz
    movsd   %xmm0, %xmm1
    mulsd   %xmm3, %xmm1
    movapd  %xmm1, 224(%rsp)
    # UL[4] = 0.5 * rL * u2L + rhoeL
    movsd   %xmm0, %xmm1
    mulsd   184(%rsp), %xmm1
    movsd   $0.5, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm6, %xmm1
    movapd  %xmm1, 232(%rsp)

    # UR[0] = rR
    movsd   %xmm7, 240(%rsp)
    # UR[1] = rR * uR
    movsd   %xmm7, %xmm1
    mulsd   %xmm8, %xmm1
    movapd  %xmm1, 248(%rsp)
    # UR[2] = rR * vRy
    movsd   %xmm7, %xmm1
    mulsd   %xmm9, %xmm1
    movapd  %xmm1, 256(%rsp)
    # UR[3] = rR * vRz
    movsd   %xmm7, %xmm1
    mulsd   %xmm10, %xmm1
    movapd  %xmm1, 264(%rsp)
    # UR[4] = 0.5 * rR * u2R + rhoeR
    movsd   %xmm7, %xmm1
    mulsd   192(%rsp), %xmm1
    movsd   $0.5, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm13, %xmm1
    movapd  %xmm1, 272(%rsp)

    # FL[0] = rL * uL
    movsd   208(%rsp), 280(%rsp)
    # FL[1] = FL[0] * uL + pL
    movsd   280(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm0
    movapd  %xmm0, 288(%rsp)
    # FL[2] = FL[0] * vLy
    movsd   280(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    movapd  %xmm0, 296(%rsp)
    # FL[3] = FL[0] * vLz
    movsd   280(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    movapd  %xmm0, 304(%rsp)
    # FL[4] = (UL[4] + pL) * uL
    movsd   232(%rsp), %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm1, %xmm0
    movapd  %xmm0, 312(%rsp)

    # FR[0] = rR * uR
    movsd   248(%rsp), 320(%rsp)
    # FR[1] = FR[0] * uR + pR
    movsd   320(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   %xmm11, %xmm0
    movapd  %xmm0, 328(%rsp)
    # FR[2] = FR[0] * vRy
    movsd   320(%rsp), %xmm0
    mulsd   %xmm9, %xmm0
    movapd  %xmm0, 336(%rsp)
    # FR[3] = FR[0] * vRz
    movsd   320(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movapd  %xmm0, 344(%rsp)
    # FR[4] = (UR[4] + pR) * uR
    movsd   272(%rsp), %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm8, %xmm0
    movapd  %xmm0, 352(%rsp)

    # Check hybrid and shock
    testq   %rax, %rax             # hybrid?
    jz      .L260
    # Check shock[f] || shock[f+1]
    movq    %r10, %rcx
    movq    (%r15, %rcx*8), %rcx
    testq   %rcx, %rcx
    jnz     .L270
    leaq    1(%r10), %rcx
    movq    (%r15, %rcx*8), %rcx
    testq   %rcx, %rcx
    jz      .L260

.L270:
    # Hybrid shock path
    # if SL > 0
    movsd   168(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .L280
    # if SR < 0
    movsd   176(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .L290
    # else: F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    jmp     .L300

.L280:
    # F = FL
    movq    16(%rsp), %rax
    leaq    280(%rsp), %rcx
    movsd   (%rcx), 0(%rax)
    movsd   8(%rcx), 8(%rax)
    movsd   16(%rcx), 16(%rax)
    movsd   24(%rcx), 24(%rax)
    movsd   32(%rcx), 32(%rax)
    jmp     .L110

.L290:
    # F = FR
    movq    16(%rsp), %rax
    leaq    320(%rsp), %rcx
    movsd   (%rcx), 0(%rax)
    movsd   8(%rcx), 8(%rax)
    movsd   16(%rcx), 16(%rax)
    movsd   24(%rcx), 24(%rax)
    movsd   32(%rcx), 32(%rax)
    jmp     .L110

.L300:
    # F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    movsd   176(%rsp), %xmm0       # SR
    movsd   168(%rsp), %xmm1       # SL
    subsd   %xmm1, %xmm0           # SR - SL
    movapd  %xmm0, 360(%rsp)       # denom
    movq    16(%rsp), %rax
    leaq    280(%rsp), %rcx        # FL
    leaq    320(%rsp), %rdx        # FR
    leaq    200(%rsp), %r8         # UL
    leaq    240(%rsp), %r9         # UR
    movsd   176(%rsp), %xmm2       # SR
    movsd   168(%rsp), %xmm3       # SL
    mulsd   %xmm3, %xmm2           # SR * SL
    movapd  %xmm2, 368(%rsp)       # SRSL

    movq    $0, %r10
.L310:
    cmpq    $5, %r10
    jge     .L312
    # F[v] = (SR * FL[v] - SL * FR[v] + SRSL * (UR[v] - UL[v])) / denom
    movsd   (%rcx, %r10*8), %xmm4
    movsd   176(%rsp), %xmm5
    mulsd   %xmm4, %xmm5           # SR * FL[v]
    movsd   (%rdx, %r10*8), %xmm4
    movsd   168(%rsp), %xmm6
    mulsd   %xmm4, %xmm6           # SL * FR[v]
    subsd   %xmm6, %xmm5           # SR*FL - SL*FR
    movsd   (%r9, %r10*8), %xmm4   # UR[v]
    movsd   (%r8, %r10*8), %xmm6   # UL[v]
    subsd   %xmm6, %xmm4           # UR - UL
    movsd   368(%rsp), %xmm6       # SRSL
    mulsd   %xmm4, %xmm6           # SRSL * (UR-UL)
    addsd   %xmm6, %xmm5           # + SRSL*(UR-UL)
    divsd   360(%rsp), %xmm5       # / denom
    movsd   %xmm5, (%rax, %r10*8)
    addq    $1, %r10
    jmp     .L310

.L312:
    jmp     .L110

.L260:
    # Normal path
    # if SL >= 0
    movsd   168(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L320

    # SL < 0, compute qs
    # qs = (rR * uR * (SR - uR) - rL * uL * (SL - uL) + pL - pR) / (rR * (SR - uR) - rL * (SL - uL))
    movsd   240(%rsp), %xmm0        # rR
    movsd   248(%rsp), %xmm1        # uR
    mulsd   %xmm1, %xmm0            # rR * uR
    movsd   176(%rsp), %xmm2        # SR
    subsd   %xmm1, %xmm2            # SR - uR
    mulsd   %xmm2, %xmm0            # rR * uR * (SR - uR)
    movapd  %xmm0, 360(%rsp)

    movsd   200(%rsp), %xmm0        # rL
    movsd   208(%rsp), %xmm1        # uL
    mulsd   %xmm1, %xmm0            # rL * uL
    movsd   168(%rsp), %xmm2        # SL
    subsd   %xmm1, %xmm2            # SL - uL
    mulsd   %xmm2, %xmm0            # rL * uL * (SL - uL)
    movsd   360(%rsp), %xmm1
    subsd   %xmm0, %xmm1            # - rL*uL*(SL-uL)
    addsd   %xmm4, %xmm1            # + pL
    subsd   %xmm11, %xmm1           # - pR
    movapd  %xmm1, 360(%rsp)        # numerator

    # denominator: rR * (SR - uR) - rL * (SL - uL)
    movsd   240(%rsp), %xmm0        # rR
    movsd   176(%rsp), %xmm1        # SR
    subsd   %xmm8, %xmm1            # - uR
    mulsd   %xmm1, %xmm0
    movsd   200(%rsp), %xmm1        # rL
    movsd   168(%rsp), %xmm2        # SL
    subsd   %xmm1, %xmm2            # - uL
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm0, 368(%rsp)        # denominator

    movsd   360(%rsp), %xmm0
    divsd   368(%rsp), %xmm0
    movapd  %xmm0, 360(%rsp)        # qs

    # nL = SL - uL
    movsd   168(%rsp), %xmm0
    subsd   %xmm1, %xmm0
    movapd  %xmm0, 368(%rsp)        # nL
    # dL = SL - qs
    movsd   168(%rsp), %xmm0
    subsd   360(%rsp), %xmm0
    movapd  %xmm0, 376(%rsp)        # dL
    # nR = SR - uR
    movsd   176(%rsp), %xmm0
    subsd   %xmm8, %xmm0
    movapd  %xmm0, 384(%rsp)        # nR
    # dR = SR - qs
    movsd   176(%rsp), %xmm0
    subsd   360(%rsp), %xmm0
    movapd  %xmm0, 392(%rsp)        # dR
    # ps = rL * nL * (qs - uL) + pL
    movsd   200(%rsp), %xmm0        # rL
    mulsd   368(%rsp), %xmm0        # * nL
    movsd   360(%rsp), %xmm1        # qs
    subsd   %xmm1, %xmm1            # qs - uL
    mulsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm0            # + pL
    movapd  %xmm0, 400(%rsp)        # ps

    # if qs >= 0
    movsd   360(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L340

    # if SR >= 0
    movsd   176(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .L350

    # else F = FR
    movq    16(%rsp), %rax
    leaq    320(%rsp), %rcx
    movsd   (%rcx), 0(%rax)
    movsd   8(%rcx), 8(%rax)
    movsd   16(%rcx), 16(%rax)
    movsd   24(%rcx), 24(%rax)
    movsd   32(%rcx), 32(%rax)
    jmp     .L110

.L340:
    # S = SL, U = UL, FF = FL
    movsd   168(%rsp), %xmm0
    movapd  %xmm0, 408(%rsp)        # S
    leaq    200(%rsp), %r8          # U = UL
    leaq    280(%rsp), %rdx         # FF = FL
    # US[0] = UL[0] * nL / dL
    movsd   200(%rsp), %xmm0
    mulsd   368(%rsp), %xmm0
    divsd   376(%rsp), %xmm0
    movapd  %xmm0, 416(%rsp)
    # US[1] = US[0] * qs
    movsd   416(%rsp), %xmm0
    mulsd   360(%rsp), %xmm0
    movapd  %xmm0, 424(%rsp)
    # US[2] = UL[2] * nL / dL
    movsd   216(%rsp), %xmm0
    mulsd   368(%rsp), %xmm0
    divsd   376(%rsp), %xmm0
    movapd  %xmm0, 432(%rsp)
    # US[3] = UL[3] * nL / dL
    movsd   224(%rsp), %xmm0
    mulsd   368(%rsp), %xmm0
    divsd   376(%rsp), %xmm0
    movapd  %xmm0, 440(%rsp)
    # US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL
    movsd   232(%rsp), %xmm0
    mulsd   368(%rsp), %xmm0
    divsd   376(%rsp), %xmm0
    movapd  %xmm0, 448(%rsp)
    movsd   400(%rsp), %xmm0        # ps
    mulsd   360(%rsp), %xmm0        # * qs
    movsd   %xmm4, %xmm1            # pL
    mulsd   %xmm1, %xmm1            # pL * uL
    subsd   %xmm1, %xmm0
    divsd   376(%rsp), %xmm0        # / dL
    addsd   448(%rsp), %xmm0
    movapd  %xmm0, 448(%rsp)
    jmp     .L360

.L350:
    # S = SR, U = UR, FF = FR
    movsd   176(%rsp), %xmm0
    movapd  %xmm0, 408(%rsp)        # S
    leaq    240(%rsp), %r8          # U = UR
    leaq    320(%rsp), %rdx         # FF = FR
    # US[0] = UR[0] * nR / dR
    movsd   240(%rsp), %xmm0
    mulsd   384(%rsp), %xmm0
    divsd   392(%rsp), %xmm0
    movapd  %xmm0, 416(%rsp)
    # US[1] = US[0] * qs
    movsd   416(%rsp), %xmm0
    mulsd   360(%rsp), %xmm0
    movapd  %xmm0, 424(%rsp)
    # US[2] = UR[2] * nR / dR
    movsd   256(%rsp), %xmm0
    mulsd   384(%rsp), %xmm0
    divsd   392(%rsp), %xmm0
    movapd  %xmm0, 432(%rsp)
    # US[3] = UR[3] * nR / dR
    movsd   264(%rsp), %xmm0
    mulsd   384(%rsp), %xmm0
    divsd   392(%rsp), %xmm0
    movapd  %xmm0, 440(%rsp)
    # US[4] = UR[4] * nR / dR + (ps * qs - pR * uR) / dR
    movsd   272(%rsp), %xmm0
    mulsd   384(%rsp), %xmm0
    divsd   392(%rsp), %xmm0
    movapd  %xmm0, 448(%rsp)
    movsd   400(%rsp), %xmm0        # ps
    mulsd   360(%rsp), %xmm0        # * qs
    movsd   %xmm11, %xmm1           # pR
    mulsd   %xmm8, %xmm1            # pR * uR
    subsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0        # / dR
    addsd   448(%rsp), %xmm0
    movapd  %xmm0, 448(%rsp)

.L360:
    # F[v] = FF[v] + S * (US[v] - U[v])
    movq    16(%rsp), %rax
    leaq    416(%rsp), %rcx         # US
    movsd   408(%rsp), %xmm0        # S
    movq    $0, %r10
.L370:
    cmpq    $5, %r10
    jge     .L372
    movsd   (%rdx, %r10*8), %xmm1
    movsd   (%rcx, %r10*8), %xmm2
    movsd   (%r8, %r10*8), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rax, %r10*8)
    addq    $1, %r10
    jmp     .L370

.L372:
    jmp     .L110

.L320:
    # SL >= 0, F = FL
    movq    16(%rsp), %rax
    leaq    280(%rsp), %rcx
    movsd   (%rcx), 0(%rax)
    movsd   8(%rcx), 8(%rax)
    movsd   16(%rcx), 16(%rax)
    movsd   24(%rcx), 24(%rax)
    movsd   32(%rcx), 32(%rax)
    jmp     .L110

.L240:
    # set F to zero
    movq    16(%rsp), %rax
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    movsd   %xmm0, 8(%rax)
    movsd   %xmm0, 16(%rax)
    movsd   %xmm0, 24(%rax)
    movsd   %xmm0, 32(%rax)
    jmp     .L110

.L110:
    # increment f
    addq    $1, %r10
    jmp     .L100

.L200:
    # done
    addq    $640, %rsp
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spark_riemann, .-spark_riemann
