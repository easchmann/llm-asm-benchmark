.file "ni_faceflux.S"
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
    subq    $512, %rsp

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

    # prevp at -80(%rbp), qm at -136(%rbp), qp at -192(%rbp)
    # riemann local arrays at -248(%rbp) (ul[5]), -288(%rbp) (ur[5]),
    # -328(%rbp) (fl[5]), -368(%rbp) (fr[5]), -408(%rbp) (us[5])

    # Main loop: c from -1 to n
    movq    $-1, %r11            # loop counter c

.Lmain_loop:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r11
    jg      .Lmain_end

    # Compute base pointer for cell c in q
    movq    %r11, %rax
    addq    $3, %rax
    imulq   $56, %rax
    movq    -16(%rbp), %r12
    addq    %r12, %rax           # %rax = base = &q[7*(c+3)]
    movq    %rax, -448(%rbp)     # save base

    # Call flattening(q, c)
    call    .Lflattening
    # result in xmm0, c in %r11 (preserved)

    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    movq    -16(%rbp), %rdi      # q
    movq    %r11, %rsi           # c
    # xmm0 already has f
    movsd   -48(%rbp), %xmm1     # smalldens
    movsd   -56(%rbp), %xmm2     # smallpres
    lea     -136(%rbp), %rdx     # qm
    lea     -192(%rbp), %rcx     # qp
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
    movq    %rax, -456(%rbp)     # save F

    # Call riemann(prevp, qm, hll, tiny, F)
    lea     -80(%rbp), %rdi      # prevp
    lea     -136(%rbp), %rsi     # qm
    movq    %r14, %rdx           # hll
    movsd   -40(%rbp), %xmm0     # tiny
    movq    -456(%rbp), %rcx     # F
    call    .Lriemann

    # cvisc
    movsd   -64(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    jbe     .Lskip_cvisc

    # Recompute base
    movq    -448(%rbp), %rax     # base

    # d = Q(c-1, VELX) - Q(c, VELX)
    movsd   -48(%rax), %xmm0     # Q(c-1, VELX)
    movsd   8(%rax), %xmm1       # Q(c, VELX)
    subsd   %xmm1, %xmm0         # d
    comisd  .LC0.0, %xmm0
    jbe     .Lskip_cvisc
    movsd   -64(%rbp), %xmm2     # cvisc
    mulsd   %xmm0, %xmm2         # nu = cvisc * d
    movsd   %xmm2, -480(%rbp)    # save nu

    # cons(a, ua) where a = &Q(c-1, 0) = base - 56
    movq    %rax, %rdx
    lea     -56(%rdx), %rdx      # a = base - 56
    movsd   0(%rdx), %xmm0       # a[DENS]
    movsd   %xmm0, -320(%rbp)    # ua[0]
    movsd   8(%rdx), %xmm1       # a[VELX]
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -328(%rbp)    # ua[1]
    movsd   16(%rdx), %xmm1      # a[VELY]
    movsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -336(%rbp)    # ua[2]
    movsd   24(%rdx), %xmm1      # a[VELZ]
    movsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -344(%rbp)    # ua[3]
    # ua[4] = 0.5 * a[DENS] * (a[VELX]^2 + a[VELY]^2 + a[VELZ]^2) + a[RHOE]
    movsd   8(%rdx), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -320(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .LC0.5, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%rdx), %xmm2      # a[RHOE]
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -352(%rbp)    # ua[4]

    # cons(b, ub) where b = &Q(c, 0) = base
    movq    %rax, %rdx           # base
    movsd   0(%rdx), %xmm0       # b[DENS]
    movsd   %xmm0, -368(%rbp)    # ub[0]
    movsd   8(%rdx), %xmm1       # b[VELX]
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -376(%rbp)    # ub[1]
    movsd   16(%rdx), %xmm1      # b[VELY]
    movsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -384(%rbp)    # ub[2]
    movsd   24(%rdx), %xmm1      # b[VELZ]
    movsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -392(%rbp)    # ub[3]
    # ub[4] = 0.5 * b[DENS] * (b[VELX]^2 + b[VELY]^2 + b[VELZ]^2) + b[RHOE]
    movsd   8(%rdx), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -368(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .LC0.5, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%rdx), %xmm2      # b[RHOE]
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -400(%rbp)    # ub[4]

    # F[v] += nu * (ua[v] - ub[v]) for v = 0..4
    movq    -456(%rbp), %rax     # F
    movsd   -320(%rbp), %xmm0
    movsd   -368(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -480(%rbp), %xmm0
    addsd   0(%rax), %xmm0
    movsd   %xmm0, 0(%rax)
    movsd   -328(%rbp), %xmm0
    movsd   -376(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -480(%rbp), %xmm0
    addsd   8(%rax), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   -336(%rbp), %xmm0
    movsd   -384(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -480(%rbp), %xmm0
    addsd   16(%rax), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   -344(%rbp), %xmm0
    movsd   -392(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -480(%rbp), %xmm0
    addsd   24(%rax), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   -352(%rbp), %xmm0
    movsd   -400(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -480(%rbp), %xmm0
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
    movsd   -192(%rbp, %rax), %xmm0
    movsd   %xmm0, -80(%rbp, %rax)
    incq    %r15
    jmp     .Lcpy
.Lcpyd:

    incq    %r11
    jmp     .Lmain_loop

.Lmain_end:
    addq    $512, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# --- flattening(const double *q, long i) ---
.Lflattening:
    # Input: %rax = base = &q[7*(c+3)]
    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    movsd   88(%rax), %xmm0       # Q(i+1, PRES)
    movsd   -24(%rax), %xmm1      # Q(i-1, PRES)
    movsd   %xmm0, -488(%rbp)     # save Q(i+1, PRES)
    movsd   %xmm1, -496(%rbp)     # save Q(i-1, PRES)
    subsd   %xmm1, %xmm0          # dp (signed)

    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    movsd   144(%rax), %xmm1
    movsd   -80(%rax), %xmm2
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
    movsd   40(%rax), %xmm0
    movsd   32(%rax), %xmm1
    mulsd   %xmm1, %xmm0          # GAMC * PRES
    movsd   -488(%rbp), %xmm1
    movsd   -496(%rbp), %xmm2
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
    movsd   64(%rax), %xmm3
    movsd   8(%rax), %xmm4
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
    # Input: %rdi = q, %rsi = c, %xmm0 = f, %xmm1 = smalldens, %xmm2 = smallpres, %rdx = qm, %rcx = qp
    movq    %rdi, -464(%rbp)      # q
    movq    %rsi, -472(%rbp)      # c
    movsd   %xmm0, -480(%rbp)     # f
    movsd   %xmm1, -488(%rbp)     # smalldens
    movsd   %xmm2, -496(%rbp)     # smallpres
    movq    %rdx, -504(%rbp)      # qm
    movq    %rcx, -512(%rbp)      # qp

    # Loop v = 0 to 6
    xorl    %ebx, %ebx

.Lrec_loop:
    cmpq    $7, %rbx
    jge     .Lrec_done

    # Compute base for cell c
    movq    -472(%rbp), %rax
    addq    $3, %rax
    imulq   $56, %rax
    movq    -464(%rbp), %r13
    addq    %r13, %rax            # rax = base

    # v*8
    movq    %rbx, %rcx
    salq    $3, %rcx              # rcx = v*8

    # Load s0..s4
    movsd   -112(%rax, %rcx), %xmm0   # s0
    movsd   -56(%rax, %rcx), %xmm1    # s1
    movsd   (%rax, %rcx), %xmm2       # s2
    movsd   56(%rax, %rcx), %xmm3     # s3
    movsd   112(%rax, %rcx), %xmm4    # s4

    # Save s0-s4 to stack for reuse
    movsd   %xmm0, -560(%rbp)
    movsd   %xmm1, -568(%rbp)
    movsd   %xmm2, -576(%rbp)
    movsd   %xmm3, -584(%rbp)
    movsd   %xmm4, -592(%rbp)

    # cp1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   -560(%rbp), %xmm5
    mulsd   .LC2, %xmm5
    movsd   -568(%rbp), %xmm6
    mulsd   .LC7, %xmm6
    subsd   %xmm6, %xmm5
    movsd   -576(%rbp), %xmm6
    mulsd   .LC11, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .LC6, %xmm5               # cp1

    # cp2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   -568(%rbp), %xmm6
    movsd   -576(%rbp), %xmm7
    mulsd   .LC5, %xmm7
    addsd   %xmm7, %xmm6
    movsd   -584(%rbp), %xmm7
    mulsd   .LC2, %xmm7
    addsd   %xmm7, %xmm6
    # cp2 = -s1 + 5*s2 + 2*s3, so we need to negate s1 contribution
    # Actually: cp2 = (-s1 + 5*s2 + 2*s3)/6
    # We computed s1 + 5*s2 + 2*s3, need to fix
    movsd   -568(%rbp), %xmm8
    subsd   %xmm8, %xmm6              # now: -s1 + 5*s2 + 2*s3
    divsd   .LC6, %xmm6               # cp2

    # cp3 = (2*s2 + 5*s3 - s4)/6
    movsd   -576(%rbp), %xmm7
    mulsd   .LC2, %xmm7
    movsd   -584(%rbp), %xmm8
    mulsd   .LC5, %xmm8
    addsd   %xmm8, %xmm7
    movsd   -592(%rbp), %xmm8
    subsd   %xmm8, %xmm7
    divsd   .LC6, %xmm7               # cp3

    # cm1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   -560(%rbp), %xmm8
    movsd   -568(%rbp), %xmm9
    mulsd   .LC5, %xmm9
    addsd   %xmm9, %xmm8
    movsd   -576(%rbp), %xmm9
    mulsd   .LC2, %xmm9
    addsd   %xmm9, %xmm8
    movsd   -560(%rbp), %xmm10
    subsd   %xmm10, %xmm8             # -s0 + 5*s1 + 2*s2
    divsd   .LC6, %xmm8               # cm1

    # cm2 = (2*s1 + 5*s2 - s3)/6
    movsd   -568(%rbp), %xmm9
    mulsd   .LC2, %xmm9
    movsd   -576(%rbp), %xmm10
    mulsd   .LC5, %xmm10
    addsd   %xmm10, %xmm9
    movsd   -584(%rbp), %xmm10
    subsd   %xmm10, %xmm9
    divsd   .LC6, %xmm9               # cm2

    # cm3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   -576(%rbp), %xmm10
    mulsd   .LC11, %xmm10
    movsd   -584(%rbp), %xmm11
    mulsd   .LC7, %xmm11
    subsd   %xmm11, %xmm10
    movsd   -592(%rbp), %xmm11
    mulsd   .LC2, %xmm11
    addsd   %xmm11, %xmm10
    divsd   .LC6, %xmm10              # cm3

    # Save cp1, cp2, cp3, cm1, cm2, cm3
    movsd   %xmm5, -600(%rbp)         # cp1
    movsd   %xmm6, -608(%rbp)         # cp2
    movsd   %xmm7, -616(%rbp)         # cp3
    movsd   %xmm8, -624(%rbp)         # cm1
    movsd   %xmm9, -632(%rbp)         # cm2
    movsd   %xmm10, -640(%rbp)        # cm3

    # b1: t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2
    movsd   -560(%rbp), %xmm11
    movsd   -568(%rbp), %xmm12
    mulsd   .LC2, %xmm12
    subsd   %xmm12, %xmm11
    addsd   -576(%rbp), %xmm11        # t1
    movsd   -560(%rbp), %xmm13
    movsd   -568(%rbp), %xmm14
    mulsd   .LC4, %xmm14
    subsd   %xmm14, %xmm13
    movsd   -576(%rbp), %xmm14
    mulsd   .LC3, %xmm14
    addsd   %xmm14, %xmm13            # u1
    mulsd   %xmm11, %xmm11
    mulsd   .LC13_12, %xmm11
    mulsd   %xmm13, %xmm13
    mulsd   .LC025, %xmm13
    addsd   %xmm13, %xmm11            # b1
    movsd   %xmm11, -648(%rbp)

    # b2: t = s1 - 2*s2 + s3; u = s1 - s3
    movsd   -568(%rbp), %xmm11
    movsd   -576(%rbp), %xmm12
    mulsd   .LC2, %xmm12
    subsd   %xmm12, %xmm11
    addsd   -584(%rbp), %xmm11        # t2
    movsd   -568(%rbp), %xmm13
    subsd   -584(%rbp), %xmm13        # u2
    mulsd   %xmm11, %xmm11
    mulsd   .LC13_12, %xmm11
    mulsd   %xmm13, %xmm13
    mulsd   .LC025, %xmm13
    addsd   %xmm13, %xmm11            # b2
    movsd   %xmm11, -656(%rbp)

    # b3: t = s2 - 2*s3 + s4; u = 3*s2 - 4*s3 + s4
    movsd   -576(%rbp), %xmm11
    movsd   -584(%rbp), %xmm12
    mulsd   .LC2, %xmm12
    subsd   %xmm12, %xmm11
    addsd   -592(%rbp), %xmm11        # t3
    movsd   -576(%rbp), %xmm13
    mulsd   .LC3, %xmm13
    movsd   -584(%rbp), %xmm14
    mulsd   .LC4, %xmm14
    subsd   %xmm14, %xmm13
    addsd   -592(%rbp), %xmm13        # u3
    mulsd   %xmm11, %xmm11
    mulsd   .LC13_12, %xmm11
    mulsd   %xmm13, %xmm13
    mulsd   .LC025, %xmm13
    addsd   %xmm13, %xmm11            # b3
    movsd   %xmm11, -664(%rbp)

    # tau = |b1 - b3|
    movsd   -648(%rbp), %xmm0
    movsd   -664(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movdqu  .LC0, %xmm2
    andps   %xmm2, %xmm0              # tau

    # b1_new = 1 + tau/(b1 + 1e-36)
    movsd   -648(%rbp), %xmm1
    movsd   .LC1e36, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   .LC1.0, %xmm1
    addsd   %xmm1, %xmm3              # b1_new
    movsd   %xmm3, -672(%rbp)

    # b2_new = 1 + tau/(b2 + 1e-36)
    movsd   -656(%rbp), %xmm1
    movsd   .LC1e36, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   .LC1.0, %xmm1
    addsd   %xmm1, %xmm3              # b2_new
    movsd   %xmm3, -680(%rbp)

    # b3_new = 1 + tau/(b3 + 1e-36)
    movsd   -664(%rbp), %xmm1
    movsd   .LC1e36, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   .LC1.0, %xmm1
    addsd   %xmm1, %xmm3              # b3_new
    movsd   %xmm3, -688(%rbp)

    # up computation
    # w1 = 0.1 * b1_new, w2 = 0.6 * b2_new, w3 = 0.3 * b3_new
    movsd   -672(%rbp), %xmm0
    mulsd   .LC01, %xmm0              # w1
    movsd   -680(%rbp), %xmm1
    mulsd   .LC06, %xmm1              # w2
    movsd   -688(%rbp), %xmm2
    mulsd   .LC03, %xmm2              # w3
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0              # sum

    # up = w1/sum * cp1 + w2/sum * cp2 + w3/sum * cp3
    movsd   -672(%rbp), %xmm3
    mulsd   .LC01, %xmm3
    divsd   %xmm0, %xmm3
    movsd   -600(%rbp), %xmm4
    mulsd   %xmm4, %xmm3              # w1/sum * cp1
    movsd   -680(%rbp), %xmm5
    mulsd   .LC06, %xmm5
    divsd   %xmm0, %xmm5
    movsd   -608(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3              # += w2/sum * cp2
    movsd   -688(%rbp), %xmm7
    mulsd   .LC03, %xmm7
    divsd   %xmm0, %xmm7
    movsd   -616(%rbp), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm3              # up
    movsd   %xmm3, -696(%rbp)

    # um computation
    # w1 = 0.3 * b1_new, w2 = 0.6 * b2_new, w3 = 0.1 * b3_new
    movsd   -672(%rbp), %xmm0
    mulsd   .LC03, %xmm0              # w1
    movsd   -680(%rbp), %xmm1
    mulsd   .LC06, %xmm1              # w2
    movsd   -688(%rbp), %xmm2
    mulsd   .LC01, %xmm2              # w3
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0              # sum

    # um = w1/sum * cm1 + w2/sum * cm2 + w3/sum * cm3
    movsd   -672(%rbp), %xmm3
    mulsd   .LC03, %xmm3
    divsd   %xmm0, %xmm3
    movsd   -624(%rbp), %xmm4
    mulsd   %xmm4, %xmm3              # w1/sum * cm1
    movsd   -680(%rbp), %xmm5
    mulsd   .LC06, %xmm5
    divsd   %xmm0, %xmm5
    movsd   -632(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3              # += w2/sum * cm2
    movsd   -688(%rbp), %xmm7
    mulsd   .LC01, %xmm7
    divsd   %xmm0, %xmm7
    movsd   -640(%rbp), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm3              # um
    movsd   %xmm3, -704(%rbp)

    # Apply flattening: um = f*um + (1-f)*s2, up = f*up + (1-f)*s2
    movsd   -480(%rbp), %xmm0         # f
    movsd   %xmm0, %xmm1
    movsd   .LC1.0, %xmm2
    subsd   %xmm0, %xmm2              # 1-f
    movsd   -704(%rbp), %xmm3         # um
    mulsd   %xmm0, %xmm3              # f*um
    movsd   -576(%rbp), %xmm4         # s2
    mulsd   %xmm2, %xmm4              # (1-f)*s2
    addsd   %xmm4, %xmm3              # um
    movsd   %xmm3, -704(%rbp)

    movsd   -696(%rbp), %xmm0         # up
    movsd   -480(%rbp), %xmm1         # f
    movsd   %xmm1, %xmm2
    movsd   .LC1.0, %xmm3
    subsd   %xmm1, %xmm3              # 1-f
    mulsd   %xmm1, %xmm0              # f*up
    movsd   -576(%rbp), %xmm4         # s2
    mulsd   %xmm3, %xmm4              # (1-f)*s2
    addsd   %xmm4, %xmm0              # up
    movsd   %xmm0, -696(%rbp)

    # Check: if (up - s2) * (s2 - um) <= 0.0, set both to s2
    movsd   -696(%rbp), %xmm0         # up
    movsd   -576(%rbp), %xmm1         # s2
    subsd   %xmm1, %xmm0              # up - s2
    movsd   -576(%rbp), %xmm2         # s2
    movsd   -704(%rbp), %xmm3         # um
    subsd   %xmm3, %xmm2              # s2 - um
    mulsd   %xmm2, %xmm0              # (up-s2)*(s2-um)
    comisd  .LC0.0, %xmm0
    ja      .Lrec_no_set

    movsd   -576(%rbp), %xmm0         # s2
    movsd   %xmm0, -704(%rbp)        # um = s2
    movsd   %xmm0, -696(%rbp)        # up = s2

.Lrec_no_set:
    # Store qm[v] and qp[v]
    movq    -504(%rbp), %rax          # qm
    movq    -512(%rbp), %rcx          # qp
    movq    %rbx, %rdx
    salq    $3, %rdx
    movsd   -704(%rbp), %xmm0         # um
    movsd   %xmm0, (%rax, %rdx)
    movsd   -696(%rbp), %xmm0         # up
    movsd   %xmm0, (%rcx, %rdx)

    incq    %rbx
    jmp     .Lrec_loop

.Lrec_done:
    # Apply density and pressure floors
    movq    -504(%rbp), %rax          # qm
    movq    -512(%rbp), %rcx          # qp
    movsd   -488(%rbp), %xmm0         # smalldens
    comisd  (%rax), %xmm0
    jbe     .Lqm_ok
    movsd   %xmm0, (%rax)
.Lqm_ok:
    movsd   -496(%rbp), %xmm0         # smallpres
    comisd  32(%rax), %xmm0
    jbe     .Lqm_ok2
    movsd   %xmm0, 32(%rax)
.Lqm_ok2:
    movsd   -488(%rbp), %xmm0
    comisd  (%rcx), %xmm0
    jbe     .Lqp_ok
    movsd   %xmm0, (%rcx)
.Lqp_ok:
    movsd   -496(%rbp), %xmm0
    comisd  32(%rcx), %xmm0
    jbe     .Lqp_ok2
    movsd   %xmm0, 32(%rcx)
.Lqp_ok2:
    ret

# --- riemann(const double *L, const double *R, int hll, double tiny, double *F) ---
.Lriemann:
    # Input: %rdi = L (prevp), %rsi = R (qm), %rdx = hll, %xmm0 = tiny, %rcx = F
    movq    %rdi, -720(%rbp)          # L
    movq    %rsi, -728(%rbp)          # R
    movq    %rdx, -736(%rbp)          # hll
    movsd   %xmm0, -744(%rbp)         # tiny
    movq    %rcx, -752(%rbp)          # F

    # m = min(L[DENS], R[DENS], L[PRES], R[PRES])
    movsd   0(%rdi), %xmm0            # L[DENS]
    movsd   0(%rsi), %xmm1            # R[DENS]
    comisd  %xmm1, %xmm0
    jbe     .Lriem_m1
    movsd   %xmm1, %xmm0
.Lriem_m1:
    movsd   32(%rdi), %xmm1            # L[PRES]
    comisd  %xmm1, %xmm0
    jbe     .Lriem_m2
    movsd   %xmm1, %xmm0
.Lriem_m2:
    movsd   32(%rsi), %xmm1            # R[PRES]
    comisd  %xmm1, %xmm0
    jbe     .Lriem_m3
    movsd   %xmm1, %xmm0
.Lriem_m3:

    # if m < tiny, F = 0
    comisd  -744(%rbp), %xmm0
    jb      .Lriem_zero

    # al = sqrt(L[GAMC] * L[PRES] / L[DENS])
    movsd   40(%rdi), %xmm0            # L[GAMC]
    movsd   32(%rdi), %xmm1            # L[PRES]
    mulsd   %xmm1, %xmm0
    movsd   0(%rdi), %xmm1             # L[DENS]
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0               # al
    movsd   %xmm0, -760(%rbp)

    # ar = sqrt(R[GAMC] * R[PRES] / R[DENS])
    movsd   40(%rsi), %xmm1            # R[GAMC]
    movsd   32(%rsi), %xmm2            # R[PRES]
    mulsd   %xmm2, %xmm1
    movsd   0(%rsi), %xmm2             # R[DENS]
    divsd   %xmm2, %xmm1
    sqrtsd  %xmm1, %xmm1               # ar
    movsd   %xmm1, -768(%rbp)

    # sl = min(L[VELX] - al, R[VELX] - ar)
    movsd   8(%rdi), %xmm2
    movsd   -760(%rbp), %xmm3
    subsd   %xmm3, %xmm2               # L[VELX] - al
    movsd   8(%rsi), %xmm3
    movsd   -768(%rbp), %xmm4
    subsd   %xmm4, %xmm3               # R[VELX] - ar
    comisd  %xmm3, %xmm2
    jbe     .Lriem_sl
    movsd   %xmm3, %xmm2
.Lriem_sl:
    movsd   %xmm2, -776(%rbp)          # sl

    # sr = max(L[VELX] + al, R[VELX] + ar)
    movsd   8(%rdi), %xmm3
    movsd   -760(%rbp), %xmm4
    addsd   %xmm4, %xmm3               # L[VELX] + al
    movsd   8(%rsi), %xmm4
    movsd   -768(%rbp), %xmm5
    addsd   %xmm5, %xmm4               # R[VELX] + ar
    comisd  %xmm4, %xmm3
    jae     .Lriem_sr
    movsd   %xmm4, %xmm3
.Lriem_sr:
    movsd   %xmm3, -784(%rbp)          # sr

    # cons(L, ul)
    movq    %rdi, %rax
    lea     -248(%rbp), %rdx           # ul
    call    .Lcons

    # cons(R, ur)
    movq    %rsi, %rax
    lea     -288(%rbp), %rdx           # ur
    call    .Lcons

    # phys(L, ul, fl)
    movq    %rdi, %rax
    lea     -248(%rbp), %rdx           # ul
    lea     -328(%rbp), %rcx           # fl
    call    .Lphys

    # phys(R, ur, fr)
    movq    %rsi, %rax
    lea     -288(%rbp), %rdx           # ur
    lea     -368(%rbp), %rcx           # fr
    call    .Lphys

    # if hll
    movq    -736(%rbp), %rax
    testq   %rax, %rax
    jz      .Lriem_no_hll

    # if sl > 0
    movsd   -776(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    jbe     .Lriem_hll_sr
    # F = fl
    movq    -752(%rbp), %rax           # F
    lea     -328(%rbp), %rdx           # fl
    movq    $0, %r15
.Lriem_hll_fl:
    cmpq    $5, %r15
    jge     .Lriem_hll_fl_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -328(%rbp, %rax), %xmm0
    movq    -752(%rbp), %r12
    movsd   %xmm0, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_hll_fl
.Lriem_hll_fl_done:
    ret

.Lriem_hll_sr:
    # if sr < 0
    movsd   -784(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    ja      .Lriem_hll_mid
    # F = fr
    movq    -752(%rbp), %rax           # F
    lea     -368(%rbp), %rdx           # fr
    movq    $0, %r15
.Lriem_hll_fr:
    cmpq    $5, %r15
    jge     .Lriem_hll_fr_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -368(%rbp, %rax), %xmm0
    movq    -752(%rbp), %r12
    movsd   %xmm0, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_hll_fr
.Lriem_hll_fr_done:
    ret

.Lriem_hll_mid:
    # F[v] = (sr*fl[v] - sl*fr[v] + sr*sl*(ur[v]-ul[v])) / (sr-sl)
    movsd   -784(%rbp), %xmm0          # sr
    movsd   -776(%rbp), %xmm1          # sl
    movsd   %xmm0, -800(%rbp)          # save sr
    movsd   %xmm1, -808(%rbp)          # save sl
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2              # sr - sl
    movsd   %xmm2, -816(%rbp)
    movq    $0, %r15
.Lriem_hll_mid_loop:
    cmpq    $5, %r15
    jge     .Lriem_hll_mid_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -328(%rbp, %rax), %xmm3    # fl[v]
    movsd   -800(%rbp), %xmm4
    mulsd   %xmm3, %xmm4               # sr * fl[v]
    movsd   -368(%rbp, %rax), %xmm3    # fr[v]
    movsd   -808(%rbp), %xmm5
    mulsd   %xmm3, %xmm5               # sl * fr[v]
    subsd   %xmm5, %xmm4               # sr*fl[v] - sl*fr[v]
    movsd   -288(%rbp, %rax), %xmm3    # ur[v]
    movsd   -248(%rbp, %rax), %xmm5    # ul[v]
    subsd   %xmm5, %xmm3               # ur[v] - ul[v]
    movsd   -800(%rbp), %xmm5
    movsd   -808(%rbp), %xmm6
    mulsd   %xmm6, %xmm5               # sr * sl
    mulsd   %xmm3, %xmm5               # sr*sl*(ur[v]-ul[v])
    addsd   %xmm5, %xmm4
    divsd   -816(%rbp), %xmm4
    movq    -752(%rbp), %r12
    movsd   %xmm4, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_hll_mid_loop
.Lriem_hll_mid_done:
    ret

.Lriem_no_hll:
    # if sl >= 0
    movsd   -776(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    jb      .Lriem_sr_check
    # F = fl
    movq    -752(%rbp), %rax
    lea     -328(%rbp), %rdx
    movq    $0, %r15
.Lriem_fl:
    cmpq    $5, %r15
    jge     .Lriem_fl_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -328(%rbp, %rax), %xmm0
    movq    -752(%rbp), %r12
    movsd   %xmm0, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_fl
.Lriem_fl_done:
    ret

.Lriem_sr_check:
    # if sr < 0
    movsd   -784(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    ja      .Lriem_mid
    # F = fr
    movq    -752(%rbp), %rax
    lea     -368(%rbp), %rdx
    movq    $0, %r15
.Lriem_fr:
    cmpq    $5, %r15
    jge     .Lriem_fr_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -368(%rbp, %rax), %xmm0
    movq    -752(%rbp), %r12
    movsd   %xmm0, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_fr
.Lriem_fr_done:
    ret

.Lriem_mid:
    # Complex calculation
    movsd   -776(%rbp), %xmm0          # sl
    movsd   -784(%rbp), %xmm1          # sr
    movsd   %xmm0, -824(%rbp)
    movsd   %xmm1, -832(%rbp)

    # lm = L[DENS] * (sl - L[VELX])
    movsd   0(%rdi), %xmm2
    movsd   -776(%rbp), %xmm3
    movsd   8(%rdi), %xmm4
    subsd   %xmm4, %xmm3               # sl - L[VELX]
    mulsd   %xmm2, %xmm3               # lm
    movsd   %xmm3, -840(%rbp)

    # rm = R[DENS] * (sr - R[VELX])
    movsd   0(%rsi), %xmm2
    movsd   -784(%rbp), %xmm3
    movsd   8(%rsi), %xmm4
    subsd   %xmm4, %xmm3               # sr - R[VELX]
    mulsd   %xmm2, %xmm3               # rm
    movsd   %xmm3, -848(%rbp)

    # contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES]) / (rm - lm)
    movsd   -848(%rbp), %xmm2
    movsd   8(%rsi), %xmm3
    mulsd   %xmm3, %xmm2               # rm * R[VELX]
    movsd   -840(%rbp), %xmm3
    movsd   8(%rdi), %xmm4
    mulsd   %xmm4, %xmm3               # lm * L[VELX]
    subsd   %xmm3, %xmm2               # rm*R[VELX] - lm*L[VELX]
    movsd   32(%rdi), %xmm3
    addsd   %xmm3, %xmm2               # + L[PRES]
    movsd   32(%rsi), %xmm3
    subsd   %xmm3, %xmm2               # - R[PRES]
    movsd   -848(%rbp), %xmm3
    movsd   -840(%rbp), %xmm4
    subsd   %xmm4, %xmm3               # rm - lm
    divsd   %xmm3, %xmm2               # contact
    movsd   %xmm2, -856(%rbp)

    # pstar = lm * (contact - L[VELX]) + L[PRES]
    movsd   -856(%rbp), %xmm2
    movsd   8(%rdi), %xmm3
    subsd   %xmm3, %xmm2               # contact - L[VELX]
    movsd   -840(%rbp), %xmm3
    mulsd   %xmm3, %xmm2               # lm * (contact - L[VELX])
    movsd   32(%rdi), %xmm3
    addsd   %xmm3, %xmm2               # + L[PRES]
    movsd   %xmm2, -864(%rbp)

    # if contact >= 0
    movsd   -856(%rbp), %xmm0
    comisd  .LC0.0, %xmm0
    jb      .Lriem_mid_r

    # star(L, ul, sl, contact, pstar, us)
    movsd   -776(%rbp), %xmm0          # sl (bound)
    movsd   -856(%rbp), %xmm1          # contact
    movsd   -864(%rbp), %xmm2          # pstar
    call    .Lstar_L

    # F[v] = fl[v] + sl * (us[v] - ul[v])
    movq    $0, %r15
.Lriem_mid_l_loop:
    cmpq    $5, %r15
    jge     .Lriem_mid_l_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -328(%rbp, %rax), %xmm3    # fl[v]
    movsd   -408(%rbp, %rax), %xmm4    # us[v]
    movsd   -248(%rbp, %rax), %xmm5    # ul[v]
    subsd   %xmm5, %xmm4               # us[v] - ul[v]
    movsd   -776(%rbp), %xmm5
    mulsd   %xmm5, %xmm4               # sl * (us[v] - ul[v])
    addsd   %xmm4, %xmm3
    movq    -752(%rbp), %r12
    movsd   %xmm3, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_mid_l_loop
.Lriem_mid_l_done:
    ret

.Lriem_mid_r:
    # star(R, ur, sr, contact, pstar, us)
    movsd   -784(%rbp), %xmm0          # sr (bound)
    movsd   -856(%rbp), %xmm1          # contact
    movsd   -864(%rbp), %xmm2          # pstar
    call    .Lstar_R

    # F[v] = fr[v] + sr * (us[v] - ur[v])
    movq    $0, %r15
.Lriem_mid_r_loop:
    cmpq    $5, %r15
    jge     .Lriem_mid_r_done
    movq    %r15, %rax
    salq    $3, %rax
    movsd   -368(%rbp, %rax), %xmm3    # fr[v]
    movsd   -408(%rbp, %rax), %xmm4    # us[v]
    movsd   -288(%rbp, %rax), %xmm5    # ur[v]
    subsd   %xmm5, %xmm4               # us[v] - ur[v]
    movsd   -784(%rbp), %xmm5
    mulsd   %xmm5, %xmm4               # sr * (us[v] - ur[v])
    addsd   %xmm4, %xmm3
    movq    -752(%rbp), %r12
    movsd   %xmm3, (%r12, %rax)
    incq    %r15
    jmp     .Lriem_mid_r_loop
.Lriem_mid_r_done:
    ret

.Lriem_zero:
    movq    -752(%rbp), %rax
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
.Lstar_L:
    # %xmm0 = bound (sl), %xmm1 = contact, %xmm2 = pstar
    # L is in -720(%rbp), ul in -248(%rbp)
    movq    -720(%rbp), %rax
    movsd   8(%rax), %xmm3             # un = L[VELX]
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4               # numer = bound - un
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5               # denom = bound - contact

    # us[0] = L[DENS] * numer / denom
    movsd   0(%rax), %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -408(%rbp)          # us[0]

    # us[2] = ul[2] * numer / denom
    movsd   16(%rax), %xmm6            # Actually ul[2] is at -248(%rbp)+16
    # Wait, ul is the conserved state, not q. Let me reload from ul.
    movsd   16(-248(%rbp)), %xmm6      # ul[2]
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -408(%rbp)          # us[2]

    # us[3] = ul[3] * numer / denom
    movsd   24(-248(%rbp)), %xmm6      # ul[3]
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -408(%rbp)          # us[3]

    # us[1] = us[0] * contact
    movsd   -408(%rbp), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm6, -408(%rbp)          # us[1]

    # us[4] = (ul[4] * numer + pstar * contact - L[PRES] * un) / denom
    movsd   32(-248(%rbp)), %xmm6      # ul[4]
    mulsd   %xmm4, %xmm6
    movsd   %xmm2, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   %xmm8, %xmm7               # pstar * contact
    addsd   %xmm7, %xmm6
    movsd   32(%rax), %xmm7            # L[PRES]
    movsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm7               # L[PRES] * un
    subsd   %xmm7, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -408(%rbp)          # us[4]
    ret

# --- star for right state ---
.Lstar_R:
    # %xmm0 = bound (sr), %xmm1 = contact, %xmm2 = pstar
    # R is in -728(%rbp), ur in -288(%rbp)
    movq    -728(%rbp), %rax
    movsd   8(%rax), %xmm3             # un = R[VELX]
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4               # numer = bound - un
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5               # denom = bound - contact

    # us[0] = R[DENS] * numer / denom
    movsd   0(%rax), %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -408(%rbp)          # us[0]

    # us[2] = ur[2] * numer / denom
    movsd   16(-288(%rbp)), %xmm6      # ur[2]
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -408(%rbp)          # us[2]

    # us[3] = ur[3] * numer / denom
    movsd   24(-288(%rbp)), %xmm6      # ur[3]
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -408(%rbp)          # us[3]

    # us[1] = us[0] * contact
    movsd   -408(%rbp), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm6, -408(%rbp)          # us[1]

    # us[4] = (ur[4] * numer + pstar * contact - R[PRES] * un) / denom
    movsd   32(-288(%rbp)), %xmm6      # ur[4]
    mulsd   %xmm4, %xmm6
    movsd   %xmm2, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   %xmm8, %xmm7               # pstar * contact
    addsd   %xmm7, %xmm6
    movsd   32(%rax), %xmm7            # R[PRES]
    movsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm7               # R[PRES] * un
    subsd   %xmm7, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -408(%rbp)          # us[4]
    ret

# --- cons(const double *q, double *u) ---
.Lcons:
    # Input: %rax = q, %rdx = u
    movsd   0(%rax), %xmm0            # q[DENS]
    movsd   %xmm0, (%rdx)
    movsd   8(%rax), %xmm1            # q[VELX]
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%rdx)
    movsd   16(%rax), %xmm1           # q[VELY]
    movsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%rdx)
    movsd   24(%rax), %xmm1           # q[VELZ]
    movsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%rdx)
    # u[4] = 0.5*q[DENS]*(q[VELX]^2+q[VELY]^2+q[VELZ]^2)+q[RHOE]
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
.Lphys:
    # Input: %rax = q, %rdx = u, %rcx = f
    movsd   8(%rax), %xmm0            # q[VELX]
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
    # f[1] += q[PRES]
    movq    %rax, %r14
    movsd   32(%r14), %xmm0
    addsd   %xmm0, 8(%r13)
    # f[4] = (u[4]+q[PRES])*q[VELX]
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
