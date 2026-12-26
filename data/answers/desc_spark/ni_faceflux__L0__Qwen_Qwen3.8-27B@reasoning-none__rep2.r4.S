.text
.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $832, %rsp

    # Save parameters
    movq    %rdi, -8(%rbp)       # n
    movq    %rsi, -16(%rbp)      # q
    movq    %rdx, -24(%rbp)      # shock
    movq    %rcx, -32(%rbp)      # hybrid
    movsd   %xmm0, -40(%rbp)     # tiny
    movsd   %xmm1, -48(%rbp)     # smalldens
    movsd   %xmm2, -56(%rbp)     # smallpres
    movsd   %xmm3, -64(%rbp)     # cvisc
    movq    %r8, -72(%rbp)       # flux

    # Main loop: c from -1 to n
    movq    $-1, %r11            # loop counter c

.Lmain_loop:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r11
    jg      .Lmain_end

    # Call flattening(q, c)
    call    .Lflattening
    # result in xmm0

    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    movq    -16(%rbp), %rdi      # q
    movq    %r11, %rsi           # c
    # xmm0 already has f
    movsd   -48(%rbp), %xmm1     # smalldens
    movsd   -56(%rbp), %xmm2     # smallpres
    lea     -768(%rbp), %rdx     # qm
    lea     -816(%rbp), %rcx     # qp
    call    .Lreconstruct

    # If c >= 0, do riemann
    testq   %r11, %r11
    js      .Lskip_riem

    # Compute hll = hybrid && (shock[c] || shock[c+1])
    movq    -32(%rbp), %rax      # hybrid
    testq   %rax, %rax
    jz      .Lhll_no
    movq    %r11, %rax
    movq    -24(%rbp), %rdx      # shock
    movq    (%rdx, %rax, 8), %rax
    testq   %rax, %rax
    jnz     .Lhll_yes
    movq    %r11, %rax
    addq    $1, %rax
    movq    (%rdx, %rax, 8), %rax
    testq   %rax, %rax
    jz      .Lhll_no
.Lhll_yes:
    movl    $1, %r14d
    jmp     .Lhll_set
.Lhll_no:
    xorl    %r14d, %r14d
.Lhll_set:

    # Compute F pointer = flux + 5*c
    movq    %r11, %rax
    imulq   $5, %rax
    movq    -72(%rbp), %rdx
    addq    %rdx, %rax           # %rax = F
    movq    %rax, -744(%rbp)     # save F

    # Call riemann(prevp, qm, hll, tiny, F)
    lea     -864(%rbp), %rdi     # prevp
    lea     -768(%rbp), %rsi     # qm
    movq    %r14, %rdx           # hll
    movsd   -40(%rbp), %xmm0     # tiny
    movq    -744(%rbp), %rcx     # F
    call    .Lriemann

    # cvisc
    movsd   -64(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    jbe     .Lskip_cvisc

    # Recompute base for c and c-1
    movq    %r11, %rax
    addq    $3, %rax
    imulq   $56, %rax
    movq    -16(%rbp), %r12
    addq    %r12, %rax           # base = &q[7*(c+3)]

    # d = Q(c-1, VELX) - Q(c, VELX)
    movsd   -48(%rax), %xmm0     # Q(c-1, VELX) = base[1-7] = base-48
    movsd   8(%rax), %xmm1       # Q(c, VELX) = base[1]
    subsd   %xmm1, %xmm0         # d
    comisd  .LC0.0, %xmm0
    jbe     .Lskip_cvisc
    movsd   -64(%rbp), %xmm2     # cvisc
    mulsd   %xmm0, %xmm2         # nu = cvisc * d
    movsd   %xmm2, -752(%rbp)    # save nu

    # cons(a, ua) where a = &Q(c-1, 0) = base - 56
    lea     -56(%rax), %rdx      # a
    movq    %rdx, %rax
    lea     -688(%rbp), %rdx     # ua
    call    .Lcons

    # cons(b, ub) where b = &Q(c, 0) = base
    movq    %rax, %rdx
    addq    $56, %rdx
    movq    %rdx, %rax
    lea     -720(%rbp), %rdx     # ub
    call    .Lcons

    # F[v] += nu * (ua[v] - ub[v]) for v = 0..4
    movq    -744(%rbp), %rax     # F
    movsd   -688(%rbp), %xmm0    # ua[0]
    movsd   -720(%rbp), %xmm1    # ub[0]
    subsd   %xmm1, %xmm0
    mulsd   -752(%rbp), %xmm0
    addsd   0(%rax), %xmm0
    movsd   %xmm0, 0(%rax)
    movsd   -696(%rbp), %xmm0    # ua[1]
    movsd   -728(%rbp), %xmm1    # ub[1]
    subsd   %xmm1, %xmm0
    mulsd   -752(%rbp), %xmm0
    addsd   8(%rax), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   -704(%rbp), %xmm0    # ua[2]
    movsd   -736(%rbp), %xmm1    # ub[2]
    subsd   %xmm1, %xmm0
    mulsd   -752(%rbp), %xmm0
    addsd   16(%rax), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   -712(%rbp), %xmm0    # ua[3]
    movsd   -744(%rbp), %xmm1    # ub[3] -- wait, -744 is F, conflict!
    # Let me use different offsets. Actually I need to re-check.
    # ua is at -688, so ua[3] = -688+24 = -664
    # ub is at -720, so ub[3] = -720+24 = -696
    movsd   -664(%rbp), %xmm0    # ua[3]
    movsd   -696(%rbp), %xmm1    # ub[3]
    subsd   %xmm1, %xmm0
    mulsd   -752(%rbp), %xmm0
    addsd   24(%rax), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   -672(%rbp), %xmm0    # ua[4]
    movsd   -704(%rbp), %xmm1    # ub[4]
    subsd   %xmm1, %xmm0
    mulsd   -752(%rbp), %xmm0
    addsd   32(%rax), %xmm0
    movsd   %xmm0, 32(%rax)

.Lskip_cvisc:

.Lskip_riem:
    # Copy qp to prevp
    movq    $0, %r15
.Lcpy:
    cmpq    $7, %r15
    jge     .Lcpyd
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -816(%rbp, %rax), %xmm0
    movsd   %xmm0, -864(%rbp, %rax)
    incq    %r15
    jmp     .Lcpy
.Lcpyd:

    incq    %r11
    jmp     .Lmain_loop

.Lmain_end:
    addq    $832, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# --- flattening(const double *q, long i) ---
.Lflattening:
    # rdi = q, rsi = i
    movq    %rsi, %rax
    addq    $3, %rax
    imulq   $56, %rax
    addq    %rdi, %rax           # base = &q[7*(i+3)]

    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    movsd   88(%rax), %xmm0       # Q(i+1, PRES) = base[5+7] = base+88
    movsd   -24(%rax), %xmm1      # Q(i-1, PRES) = base[5-7] = base-24
    movsd   %xmm0, -912(%rbp)     # save Q(i+1, PRES)
    movsd   %xmm1, -920(%rbp)     # save Q(i-1, PRES)
    subsd   %xmm1, %xmm0          # dp (signed)

    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    movsd   144(%rax), %xmm1      # Q(i+2, PRES) = base[5+14] = base+144
    movsd   -80(%rax), %xmm2      # Q(i-2, PRES) = base[5-14] = base-80
    subsd   %xmm2, %xmm1          # dp2 (signed)

    # abs
    movdqu  .LC0, %xmm3
    andps   %xmm3, %xmm0          # abs(dp)
    movdqu  .LC0, %xmm4
    andps   %xmm4, %xmm1          # abs(dp2)

    # b = abs(dp) / (abs(dp2) > 1e-99 ? abs(dp2) : 1e-99)
    movsd   .LC1e99, %xmm5
    comisd  %xmm5, %xmm1
    jbe     .Lfl_use_1e99
    movsd   %xmm1, %xmm6
    jmp     .Lfl_div_b
.Lfl_use_1e99:
    movsd   %xmm5, %xmm6
.Lfl_div_b:
    movsd   %xmm0, %xmm7
    divsd   %xmm6, %xmm7          # b

    # z = dp_signed / (Q(i, GAMC) * Q(i, PRES))
    movsd   40(%rax), %xmm0       # Q(i, GAMC) = base[5]
    movsd   32(%rax), %xmm1       # Q(i, PRES) = base[4]
    mulsd   %xmm1, %xmm0          # GAMC * PRES
    movsd   -912(%rbp), %xmm1
    movsd   -920(%rbp), %xmm2
    subsd   %xmm2, %xmm1          # signed dp
    divsd   %xmm0, %xmm1          # z

    # a = (0.85 - b) / 0.10, clamped to [0,1]
    movsd   .LC085, %xmm0
    subsd   %xmm7, %xmm0
    divsd   .LC010, %xmm0
    comisd  .LC1.0, %xmm0
    jbe     .Lfl3
    movsd   .LC1.0, %xmm0
.Lfl3:
    comisd  .LC0.0, %xmm0
    jbe     .Lfl4
    movsd   .LC0.0, %xmm0
.Lfl4:

    # f = 1.0 initially
    movsd   .LC1.0, %xmm2
    # if Q(i+1, VELX) < Q(i, VELX)
    movsd   64(%rax), %xmm3       # Q(i+1, VELX) = base[1+7] = base+64
    movsd   8(%rax), %xmm4        # Q(i, VELX) = base[1]
    comisd  %xmm4, %xmm3
    jnb     .Lfl5
    # fz = (0.75 - z) / 0.50
    movsd   .LC075, %xmm5
    subsd   %xmm1, %xmm5
    divsd   .LC050, %xmm5
    comisd  .LC1.0, %xmm5
    jbe     .Lfl6
    movsd   .LC1.0, %xmm5
.Lfl6:
    # f = max(a, fz)
    comisd  %xmm5, %xmm0
    jbe     .Lfl7
    movsd   %xmm5, %xmm2
    jmp     .Lfl8
.Lfl7:
    movsd   %xmm0, %xmm2
.Lfl8:
.Lfl5:
    # f = min(f, 1.0)
    comisd  .LC1.0, %xmm2
    jbe     .Lfl9
    movsd   .LC1.0, %xmm2
.Lfl9:
    movsd   %xmm2, %xmm0          # return in xmm0
    ret

# --- reconstruct(const double *q, long i, double f, double smalldens, double smallpres, double *qm, double *qp) ---
.Lreconstruct:
    # rdi=q, rsi=i, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp
    movq    %rdi, -928(%rbp)
    movq    %rsi, -936(%rbp)
    movsd   %xmm0, -944(%rbp)     # f
    movsd   %xmm1, -952(%rbp)     # smalldens
    movsd   %xmm2, -960(%rbp)     # smallpres
    movq    %rdx, -968(%rbp)      # qm
    movq    %rcx, -976(%rbp)      # qp

    # Loop v = 0 to 6
    xorl    %ebx, %ebx

.Lrec_loop:
    cmpq    $7, %rbx
    jge     .Lrec_done

    # Compute base for cell i
    movq    -936(%rbp), %rax
    addq    $3, %rax
    imulq   $56, %rax
    movq    -928(%rbp), %r13
    addq    %r13, %rax            # base

    # v*8
    movq    %rbx, %rcx
    salq    $3, %rcx

    # Load s0..s4
    movsd   -112(%rax, %rcx), %xmm0   # s0 = Q(i-2, v)
    movsd   -56(%rax, %rcx), %xmm1    # s1 = Q(i-1, v)
    movsd   (%rax, %rcx), %xmm2       # s2 = Q(i, v)
    movsd   56(%rax, %rcx), %xmm3     # s3 = Q(i+1, v)
    movsd   112(%rax, %rcx), %xmm4    # s4 = Q(i+2, v)

    # Save s0-s4
    movsd   %xmm0, -984(%rbp)
    movsd   %xmm1, -992(%rbp)
    movsd   %xmm2, -1000(%rbp)
    movsd   %xmm3, -1008(%rbp)
    movsd   %xmm4, -1016(%rbp)

    # cp1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   -984(%rbp), %xmm5
    mulsd   .LC2, %xmm5
    movsd   -992(%rbp), %xmm6
    mulsd   .LC7, %xmm6
    subsd   %xmm6, %xmm5
    movsd   -1000(%rbp), %xmm6
    mulsd   .LC11, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .LC6, %xmm5

    # cp2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   -992(%rbp), %xmm6
    negsd   %xmm6
    movsd   -1000(%rbp), %xmm7
    mulsd   .LC5, %xmm7
    addsd   %xmm7, %xmm6
    movsd   -1008(%rbp), %xmm7
    mulsd   .LC2, %xmm7
    addsd   %xmm7, %xmm6
    divsd   .LC6, %xmm6

    # cp3 = (2*s2 + 5*s3 - s4)/6
    movsd   -1000(%rbp), %xmm7
    mulsd   .LC2, %xmm7
    movsd   -1008(%rbp), %xmm8
    mulsd   .LC5, %xmm8
    addsd   %xmm8, %xmm7
    movsd   -1016(%rbp), %xmm8
    negsd   %xmm8
    addsd   %xmm8, %xmm7
    divsd   .LC6, %xmm7

    # cm1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   -984(%rbp), %xmm8
    negsd   %xmm8
    movsd   -992(%rbp), %xmm9
    mulsd   .LC5, %xmm9
    addsd   %xmm9, %xmm8
    movsd   -1000(%rbp), %xmm9
    mulsd   .LC2, %xmm9
    addsd   %xmm9, %xmm8
    divsd   .LC6, %xmm8

    # cm2 = (2*s1 + 5*s2 - s3)/6
    movsd   -992(%rbp), %xmm9
    mulsd   .LC2, %xmm9
    movsd   -1000(%rbp), %xmm10
    mulsd   .LC5, %xmm10
    addsd   %xmm10, %xmm9
    movsd   -1008(%rbp), %xmm10
    negsd   %xmm10
    addsd   %xmm10, %xmm9
    divsd   .LC6, %xmm9

    # cm3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   -1000(%rbp), %xmm10
    mulsd   .LC11, %xmm10
    movsd   -1008(%rbp), %xmm11
    mulsd   .LC7, %xmm11
    subsd   %xmm11, %xmm10
    movsd   -1016(%rbp), %xmm11
    mulsd   .LC2, %xmm11
    addsd   %xmm11, %xmm10
    divsd   .LC6, %xmm10

    # Save cp1, cp2, cp3, cm1, cm2, cm3
    movsd   %xmm5, -1024(%rbp)   # cp1
    movsd   %xmm6, -1032(%rbp)   # cp2
    movsd   %xmm7, -1040(%rbp)   # cp3
    movsd   %xmm8, -1048(%rbp)   # cm1
    movsd   %xmm9, -1056(%rbp)   # cm2
    movsd   %xmm10, -1064(%rbp)  # cm3

    # b1: t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2
    movsd   -984(%rbp), %xmm11
    movsd   -992(%rbp), %xmm12
    mulsd   .LC2, %xmm12
    subsd   %xmm12, %xmm11
    addsd   -1000(%rbp), %xmm11  # t1
    movsd   -984(%rbp), %xmm13
    movsd   -992(%rbp), %xmm14
    mulsd   .LC4, %xmm14
    subsd   %xmm14, %xmm13
    movsd   -1000(%rbp), %xmm14
    mulsd   .LC3, %xmm14
    addsd   %xmm14, %xmm13       # u1
    mulsd   %xmm11, %xmm11
    mulsd   .LC13_12, %xmm11
    mulsd   %xmm13, %xmm13
    mulsd   .LC025, %xmm13
    addsd   %xmm13, %xmm11       # b1
    movsd   %xmm11, -1072(%rbp)

    # b2: t = s1 - 2*s2 + s3; u = s1 - s3
    movsd   -992(%rbp), %xmm11
    movsd   -1000(%rbp), %xmm12
    mulsd   .LC2, %xmm12
    subsd   %xmm12, %xmm11
    addsd   -1008(%rbp), %xmm11  # t2
    movsd   -992(%rbp), %xmm13
    subsd   -1008(%rbp), %xmm13  # u2
    mulsd   %xmm11, %xmm11
    mulsd   .LC13_12, %xmm11
    mulsd   %xmm13, %xmm13
    mulsd   .LC025, %xmm13
    addsd   %xmm13, %xmm11       # b2
    movsd   %xmm11, -1080(%rbp)

    # b3: t = s2 - 2*s3 + s4; u = 3*s2 - 4*s3 + s4
    movsd   -1000(%rbp), %xmm11
    movsd   -1008(%rbp), %xmm12
    mulsd   .LC2, %xmm12
    subsd   %xmm12, %xmm11
    addsd   -1016(%rbp), %xmm11  # t3
    movsd   -1000(%rbp), %xmm13
    mulsd   .LC3, %xmm13
    movsd   -1008(%rbp), %xmm14
    mulsd   .LC4, %xmm14
    subsd   %xmm14, %xmm13
    addsd   -1016(%rbp), %xmm13  # u3
    mulsd   %xmm11, %xmm11
    mulsd   .LC13_12, %xmm11
    mulsd   %xmm13, %xmm13
    mulsd   .LC025, %xmm13
    addsd   %xmm13, %xmm11       # b3
    movsd   %xmm11, -1088(%rbp)

    # tau = |b1 - b3|
    movsd   -1072(%rbp), %xmm0
    movsd   -1088(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movdqu  .LC0, %xmm2
    andps   %xmm2, %xmm0         # tau

    # b1_new = 1 + tau/(b1 + 1e-36)
    movsd   -1072(%rbp), %xmm1
    movsd   .LC1e36, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   .LC1.0, %xmm1
    addsd   %xmm1, %xmm3
    movsd   %xmm3, -1096(%rbp)

    # b2_new = 1 + tau/(b2 + 1e-36)
    movsd   -1080(%rbp), %xmm1
    movsd   .LC1e36, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   .LC1.0, %xmm1
    addsd   %xmm1, %xmm3
    movsd   %xmm3, -1104(%rbp)

    # b3_new = 1 + tau/(b3 + 1e-36)
    movsd   -1088(%rbp), %xmm1
    movsd   .LC1e36, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   .LC1.0, %xmm1
    addsd   %xmm1, %xmm3
    movsd   %xmm3, -1112(%rbp)

    # up computation
    movsd   -1096(%rbp), %xmm0
    mulsd   .LC01, %xmm0
    movsd   -1104(%rbp), %xmm1
    mulsd   .LC06, %xmm1
    movsd   -1112(%rbp), %xmm2
    mulsd   .LC03, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0         # sum

    movsd   -1096(%rbp), %xmm3
    mulsd   .LC01, %xmm3
    divsd   %xmm0, %xmm3
    movsd   -1024(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -1104(%rbp), %xmm5
    mulsd   .LC06, %xmm5
    divsd   %xmm0, %xmm5
    movsd   -1032(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3
    movsd   -1112(%rbp), %xmm7
    mulsd   .LC03, %xmm7
    divsd   %xmm0, %xmm7
    movsd   -1040(%rbp), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm3
    movsd   %xmm3, -1120(%rbp)   # up

    # um computation
    movsd   -1096(%rbp), %xmm0
    mulsd   .LC03, %xmm0
    movsd   -1104(%rbp), %xmm1
    mulsd   .LC06, %xmm1
    movsd   -1112(%rbp), %xmm2
    mulsd   .LC01, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0         # sum

    movsd   -1096(%rbp), %xmm3
    mulsd   .LC03, %xmm3
    divsd   %xmm0, %xmm3
    movsd   -1048(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -1104(%rbp), %xmm5
    mulsd   .LC06, %xmm5
    divsd   %xmm0, %xmm5
    movsd   -1056(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3
    movsd   -1112(%rbp), %xmm7
    mulsd   .LC01, %xmm7
    divsd   %xmm0, %xmm7
    movsd   -1064(%rbp), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm3
    movsd   %xmm3, -1128(%rbp)   # um

    # Apply flattening
    movsd   -944(%rbp), %xmm0    # f
    movsd   .LC1.0, %xmm1
    subsd   %xmm0, %xmm1         # 1-f
    movsd   -1128(%rbp), %xmm2   # um
    mulsd   %xmm0, %xmm2
    movsd   -1000(%rbp), %xmm3   # s2
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -1128(%rbp)

    movsd   -1120(%rbp), %xmm0   # up
    mulsd   %xmm0, %xmm0         # wait, need f*up
    # Redo: up_new = f*up + (1-f)*s2
    movsd   -1120(%rbp), %xmm2
    movsd   -944(%rbp), %xmm0
    mulsd   %xmm0, %xmm2
    movsd   -1000(%rbp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -1120(%rbp)

    # Check: if (up - s2) * (s2 - um) <= 0.0
    movsd   -1120(%rbp), %xmm0   # up
    movsd   -1000(%rbp), %xmm1   # s2
    subsd   %xmm1, %xmm0         # up - s2
    movsd   -1000(%rbp), %xmm2   # s2
    movsd   -1128(%rbp), %xmm3   # um
    subsd   %xmm3, %xmm2         # s2 - um
    mulsd   %xmm2, %xmm0         # (up-s2)*(s2-um)
    comisd  .LC0.0, %xmm0
    ja      .Lrec_no_set

    movsd   -1000(%rbp), %xmm0   # s2
    movsd   %xmm0, -1128(%rbp)  # um = s2
    movsd   %xmm0, -1120(%rbp)  # up = s2

.Lrec_no_set:
    # Store qm[v] and qp[v]
    movq    -968(%rbp), %rax
    movq    -976(%rbp), %rcx
    movq    %rbx, %rdx
    salq    $3, %rdx
    movsd   -1128(%rbp), %xmm0
    movsd   %xmm0, (%rax, %rdx)
    movsd   -1120(%rbp), %xmm0
    movsd   %xmm0, (%rcx, %rdx)

    incq    %rbx
    jmp     .Lrec_loop

.Lrec_done:
    # Apply density and pressure floors
    movq    -968(%rbp), %rax
    movq    -976(%rbp), %rcx
    movsd   -952(%rbp), %xmm0
    comisd  (%rax), %xmm0
    jbe     .Lqm_ok
    movsd   %xmm0, (%rax)
.Lqm_ok:
    movsd   -960(%rbp), %xmm0
    comisd  32(%rax), %xmm0
    jbe     .Lqm_ok2
    movsd   %xmm0, 32(%rax)
.Lqm_ok2:
    movsd   -952(%rbp), %xmm0
    comisd  (%rcx), %xmm0
    jbe     .Lqp_ok
    movsd   %xmm0, (%rcx)
.Lqp_ok:
    movsd   -960(%rbp), %xmm0
    comisd  32(%rcx), %xmm0
    jbe     .Lqp_ok2
    movsd   %xmm0, 32(%rcx)
.Lqp_ok2:
    ret

# --- riemann(const double *L, const double *R, int hll, double tiny, double *F) ---
.Lriemann:
    # rdi=L, rsi=R, rdx=hll, xmm0=tiny, rcx=F
    movq    %rdi, -1136(%rbp)
    movq    %rsi, -1144(%rbp)
    movq    %rdx, -1152(%rbp)
    movsd   %xmm0, -1160(%rbp)
    movq    %rcx, -1168(%rbp)

    # m = min(L[DENS], R[DENS], L[PRES], R[PRES])
    movsd   0(%rdi), %xmm0
    movsd   0(%rsi), %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lriem_m1
    movsd   %xmm1, %xmm0
.Lriem_m1:
    movsd   32(%rdi), %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lriem_m2
    movsd   %xmm1, %xmm0
.Lriem_m2:
    movsd   32(%rsi), %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lriem_m3
    movsd   %xmm1, %xmm0
.Lriem_m3:

    comisd  -1160(%rbp), %xmm0
    jb      .Lriem_zero

    # al = sqrt(L[GAMC]*L[PRES]/L[DENS])
    movsd   40(%rdi), %xmm0
    movsd   32(%rdi), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   0(%rdi), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -1176(%rbp)

    # ar = sqrt(R[GAMC]*R[PRES]/R[DENS])
    movsd   40(%rsi), %xmm1
    movsd   32(%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   0(%rsi), %xmm2
    divsd   %xmm2, %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, -1184(%rbp)

    # sl = min(L[VELX]-al, R[VELX]-ar)
    movsd   8(%rdi), %xmm2
    movsd   -1176(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   8(%rsi), %xmm3
    movsd   -1184(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    comisd  %xmm3, %xmm2
    jbe     .Lriem_sl
    movsd   %xmm3, %xmm2
.Lriem_sl:
    movsd   %xmm2, -1192(%rbp)

    # sr = max(L[VELX]+al, R[VELX]+ar)
    movsd   8(%rdi), %xmm3
    movsd   -1176(%rbp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   8(%rsi), %xmm4
    movsd   -1184(%rbp), %xmm5
    addsd   %xmm5, %xmm4
    comisd  %xmm4, %xmm3
    jae     .Lriem_sr
    movsd   %xmm4, %xmm3
.Lriem_sr:
    movsd   %xmm3, -1200(%rbp)

    # cons(L, ul)
    movq    %rdi, %rax
    lea     -1240(%rbp), %rdx
    call    .Lcons

    # cons(R, ur)
    movq    %rsi, %rax
    lea     -1280(%rbp), %rdx
    call    .Lcons

    # phys(L, ul, fl)
    movq    %rdi, %rax
    lea     -1240(%rbp), %rdx
    lea     -1320(%rbp), %rcx
    call    .Lphys

    # phys(R, ur, fr)
    movq    %rsi, %rax
    lea     -1280(%rbp), %rdx
    lea     -1360(%rbp), %rcx
    call    .Lphys

    # if hll
    movq    -1152(%rbp), %rax
    testq   %rax, %rax
    jz      .Lriem_no_hll

    # if sl > 0
    movsd   -1192(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    jbe     .Lriem_hll_sr
    # F = fl
    movq    -1168(%rbp), %rax
    lea     -1320(%rbp), %rdx
    movq    $0, %r15
.Lriem_hll_fl:
    cmpq    $5, %r15
    jge     .Lriem_hll_fl_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -1320(%rbp, %rax), %xmm0
    movq    -1168(%rbp), %r12
    movsd   %xmm0, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_hll_fl
.Lriem_hll_fl_done:
    ret

.Lriem_hll_sr:
    movsd   -1200(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    ja      .Lriem_hll_mid
    # F = fr
    movq    -1168(%rbp), %rax
    lea     -1360(%rbp), %rdx
    movq    $0, %r15
.Lriem_hll_fr:
    cmpq    $5, %r15
    jge     .Lriem_hll_fr_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -1360(%rbp, %rax), %xmm0
    movq    -1168(%rbp), %r12
    movsd   %xmm0, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_hll_fr
.Lriem_hll_fr_done:
    ret

.Lriem_hll_mid:
    movsd   -1200(%rbp), %xmm0
    movsd   -1192(%rbp), %xmm1
    movsd   %xmm0, -1216(%rbp)
    movsd   %xmm1, -1224(%rbp)
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, -1232(%rbp)
    movq    $0, %r15
.Lriem_hll_mid_loop:
    cmpq    $5, %r15
    jge     .Lriem_hll_mid_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -1320(%rbp, %rax), %xmm3
    movsd   -1216(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   -1360(%rbp, %rax), %xmm3
    movsd   -1224(%rbp), %xmm5
    mulsd   %xmm3, %xmm5
    subsd   %xmm5, %xmm4
    movsd   -1280(%rbp, %rax), %xmm3
    movsd   -1240(%rbp, %rax), %xmm5
    subsd   %xmm5, %xmm3
    movsd   -1216(%rbp), %xmm5
    movsd   -1224(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    divsd   -1232(%rbp), %xmm4
    movq    -1168(%rbp), %r12
    movsd   %xmm4, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_hll_mid_loop
.Lriem_hll_mid_done:
    ret

.Lriem_no_hll:
    movsd   -1192(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    jb      .Lriem_sr_check
    # F = fl
    movq    -1168(%rbp), %rax
    lea     -1320(%rbp), %rdx
    movq    $0, %r15
.Lriem_fl:
    cmpq    $5, %r15
    jge     .Lriem_fl_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -1320(%rbp, %rax), %xmm0
    movq    -1168(%rbp), %r12
    movsd   %xmm0, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_fl
.Lriem_fl_done:
    ret

.Lriem_sr_check:
    movsd   -1200(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    ja      .Lriem_mid
    # F = fr
    movq    -1168(%rbp), %rax
    lea     -1360(%rbp), %rdx
    movq    $0, %r15
.Lriem_fr:
    cmpq    $5, %r15
    jge     .Lriem_fr_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -1360(%rbp, %rax), %xmm0
    movq    -1168(%rbp), %r12
    movsd   %xmm0, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_fr
.Lriem_fr_done:
    ret

.Lriem_mid:
    movsd   -1192(%rbp), %xmm0
    movsd   -1200(%rbp), %xmm1
    movsd   %xmm0, -1248(%rbp)
    movsd   %xmm1, -1256(%rbp)

    movsd   0(%rdi), %xmm2
    movsd   -1192(%rbp), %xmm3
    movsd   8(%rdi), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, -1264(%rbp)

    movsd   0(%rsi), %xmm2
    movsd   -1200(%rbp), %xmm3
    movsd   8(%rsi), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, -1272(%rbp)

    movsd   -1272(%rbp), %xmm2
    movsd   8(%rsi), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -1264(%rbp), %xmm3
    movsd   8(%rdi), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    movsd   32(%rdi), %xmm3
    addsd   %xmm3, %xmm2
    movsd   32(%rsi), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -1272(%rbp), %xmm3
    movsd   -1264(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, -1288(%rbp)

    movsd   -1288(%rbp), %xmm2
    movsd   8(%rdi), %xmm3
    subsd   %xmm3, %xmm2
    movsd   -1264(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   32(%rdi), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -1296(%rbp)

    movsd   -1288(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    jb      .Lriem_mid_r

    movsd   -1192(%rbp), %xmm0
    movsd   -1288(%rbp), %xmm1
    movsd   -1296(%rbp), %xmm2
    call    .Lstar_L

    movq    $0, %r15
.Lriem_mid_l_loop:
    cmpq    $5, %r15
    jge     .Lriem_mid_l_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -1320(%rbp, %rax), %xmm3
    movsd   -1400(%rbp, %rax), %xmm4
    movsd   -1240(%rbp, %rax), %xmm5
    subsd   %xmm5, %xmm4
    movsd   -1192(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    movq    -1168(%rbp), %r12
    movsd   %xmm3, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_mid_l_loop
.Lriem_mid_l_done:
    ret

.Lriem_mid_r:
    movsd   -1200(%rbp), %xmm0
    movsd   -1288(%rbp), %xmm1
    movsd   -1296(%rbp), %xmm2
    call    .Lstar_R

    movq    $0, %r15
.Lriem_mid_r_loop:
    cmpq    $5, %r15
    jge     .Lriem_mid_r_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -1360(%rbp, %rax), %xmm3
    movsd   -1400(%rbp, %rax), %xmm4
    movsd   -1280(%rbp, %rax), %xmm5
    subsd   %xmm5, %xmm4
    movsd   -1200(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    movq    -1168(%rbp), %r12
    movsd   %xmm3, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_mid_r_loop
.Lriem_mid_r_done:
    ret

.Lriem_zero:
    movq    -1168(%rbp), %rax
    xorl    %r15d, %r15d
.Lriem_zero_loop:
    cmpq    $5, %r15
    jge     .Lriem_zero_done
    movq    %r15, %rax
    salq    $3, %rax
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    incq    %r15
    jmp     .Lriem_zero_loop
.Lriem_zero_done:
    ret

# --- star for left state ---
# xmm0=bound, xmm1=contact, xmm2=pstar
# L at -1136(%rbp), ul at -1240(%rbp), us at -1400(%rbp)
.Lstar_L:
    movq    -1136(%rbp), %rax
    movsd   8(%rax), %xmm3
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5

    movsd   0(%rax), %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -1400(%rbp)

    movsd   16(-1240(%rbp)), %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -1400(%rbp)

    movsd   24(-1240(%rbp)), %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -1400(%rbp)

    movsd   -1400(%rbp), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm6, -1408(%rbp)

    movsd   32(-1240(%rbp)), %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm2, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    movsd   32(%rax), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -1432(%rbp)
    ret

# --- star for right state ---
# xmm0=bound, xmm1=contact, xmm2=pstar
# R at -1144(%rbp), ur at -1280(%rbp), us at -1400(%rbp)
.Lstar_R:
    movq    -1144(%rbp), %rax
    movsd   8(%rax), %xmm3
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5

    movsd   0(%rax), %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -1400(%rbp)

    movsd   16(-1280(%rbp)), %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -1400(%rbp)

    movsd   24(-1280(%rbp)), %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -1400(%rbp)

    movsd   -1400(%rbp), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm6, -1408(%rbp)

    movsd   32(-1280(%rbp)), %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm2, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    movsd   32(%rax), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -1432(%rbp)
    ret

# --- cons(const double *q, double *u) ---
# rax=q, rdx=u
.Lcons:
    movsd   0(%rax), %xmm0
    movsd   %xmm0, (%rdx)
    movsd   8(%rax), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%rdx)
    movsd   16(%rax), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%rdx)
    movsd   24(%rax), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%rdx)
    movsd   8(%rax), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   0(%rax), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .LC0.5, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%rax), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%rdx)
    ret

# --- phys(const double *q, const double *u, double *f) ---
# rax=q, rdx=u, rcx=f
.Lphys:
    movsd   8(%rax), %xmm0
    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    $0, %r15
.Lphys_loop:
    cmpq    $5, %r15
    jge     .Lphys_loop_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   (%r12, %rax), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13, %rax)
    incq    %r15
    jmp     .Lphys_loop
.Lphys_loop_done:
    movq    %rax, %r14
    movsd   32(%r14), %xmm0
    addsd   %xmm0, 8(%r13)
    movsd   32(%r12), %xmm0
    movsd   32(%r14), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r14), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r13)
    ret

.section .rodata
.LC0:
    .long   0x7fffffff
    .long   0x7fffffff
.LC1e99:
    .double 1e-99
.LC1e36:
    .double 1e-36
.LC085:
    .double 0.85
.LC010:
    .double 0.10
.LC1.0:
    .double 1.0
.LC0.0:
    .double 0.0
.LC075:
    .double 0.75
.LC050:
    .double 0.50
.LC2:
    .double 2.0
.LC3:
    .double 3.0
.LC4:
    .double 4.0
.LC5:
    .double 5.0
.LC6:
    .double 6.0
.LC7:
    .double 7.0
.LC11:
    .double 11.0
.LC0.5:
    .double 0.5
.LC13_12:
    .double 13.0/12.0
.LC025:
    .double 0.25
.LC01:
    .double 0.1
.LC06:
    .double 0.6
.LC03:
    .double 0.3

.section .note.GNU-stack, "", @progbits
.size ni_faceflux, .-ni_faceflux
