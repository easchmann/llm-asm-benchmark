# ni_faceflux - x86-64 System V, GNU as, AT&T syntax
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# Args: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens,
#       xmm2=smallpres, xmm3=cvisc, r8=flux
#
# Stack layout (rsp-relative):
#   prevp[7]        0..55
#   qm[7]          64..119
#   qp[7]         128..183
#   ul[5]         192..231
#   ur[5]         240..279
#   fl[5]         288..327
#   fr[5]         336..375
#   us[5]         384..423
#   hybrid        424
#   cvisc         432
#   tiny          440
#   smalldens     448
#   smallpres     456
#   sl            464
#   sr            472
#
# Registers kept across the whole loop:
#   rbx = c, r12 = flux, r13 = q, r14 = shock, r15 = n

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function
    .p2align 4
ni_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $488, %rsp

    movq  %rdi,  %r15                 # n
    movq  %rsi,  %r13                 # q
    movq  %rdx,  %r14                 # shock
    movq  %r8,   %r12                 # flux
    movq  %rcx,  424(%rsp)            # hybrid
    movsd %xmm0, 440(%rsp)            # tiny
    movsd %xmm1, 448(%rsp)            # smalldens
    movsd %xmm2, 456(%rsp)            # smallpres
    movsd %xmm3, 432(%rsp)            # cvisc
    movq  $-1,   %rbx                 # c = -1

.Lloop:
    # r10 = &Q(c,0) = q + 56*c + 168
    movq  %rbx,  %r10
    imulq $56, %r10, %r10
    addq  $168, %r10
    addq  %r13, %r10

    # ---------------- flattening(q, c) -> xmm15 ----------------
    # dp = |Q(c+1,PRES) - Q(c-1,PRES)|, dp2 = |Q(c+2,PRES) - Q(c-2,PRES)|
    movsd 88(%r10), %xmm0             # Q(c+1,PRES)
    subsd -24(%r10), %xmm0            # dp
    movsd 144(%r10), %xmm1            # Q(c+2,PRES)
    subsd -80(%r10), %xmm1            # dp2
    andpd .Lc_abs(%rip), %xmm0        # |dp|
    andpd .Lc_abs(%rip), %xmm1        # |dp2|
    movsd 40(%r10), %xmm2             # gamma
    mulsd 32(%r10), %xmm2             # gamma * p
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3                # z = |dp| / (gamma*p)
    maxsd .Lc_eps99(%rip), %xmm1      # dp2 = max(|dp2|, 1e-99)
    divsd %xmm1, %xmm0                # b = |dp| / max(|dp2|,1e-99)
    movsd .Lc_p85(%rip), %xmm4
    subsd %xmm0, %xmm4                # 0.85 - b
    divsd .Lc_tenth(%rip), %xmm4      # a = (0.85-b)/0.10
    minsd .Lc_one(%rip), %xmm4
    maxsd .Lc_zero(%rip), %xmm4       # a clamped to [0,1]
    movsd .Lc_one(%rip), %xmm15       # f = 1.0 (default; a is NOT used otherwise)
    movsd 64(%r10), %xmm5             # Q(c+1,VELX)
    comisd 8(%r10), %xmm5             # Q(c+1,VX) < Q(c,VX)?
    jp    .Lflat_done
    jnb   .Lflat_done
    movsd .Lc_p75(%rip), %xmm6
    subsd %xmm3, %xmm6                # 0.75 - z
    divsd .Lc_half(%rip), %xmm6       # fz
    minsd .Lc_one(%rip), %xmm6
    maxsd %xmm6, %xmm4                # f = max(a, fz)
    movapd %xmm4, %xmm15
.Lflat_done:
    minsd .Lc_one(%rip), %xmm15       # final clamp f = min(f,1)

    # ---------------- reconstruct(q, c, f) -> qm, qp ----------------
    movsd .Lc_one(%rip), %xmm14       # one_minus_f = 1 - f
    subsd %xmm15, %xmm14
    xorl  %r11d, %r11d                # v = 0
.Lres_v:
    movq  %r10, %rax
    leaq  (%rax,%r11,8), %rax         # &Q(c, v)
    subq  $112, %rax                  # &Q(c-2, v)
    movsd (%rax), %xmm1               # s0
    movsd 56(%rax), %xmm2             # s1
    movsd 112(%rax), %xmm3            # s2
    movsd 168(%rax), %xmm4            # s3
    movsd 224(%rax), %xmm5            # s4

    # candidate polynomials, all divided by 6.0
    movapd %xmm1, %xmm6
    mulsd .Lc_two(%rip), %xmm6
    movapd %xmm2, %xmm0
    mulsd .Lc_seven(%rip), %xmm0
    subsd %xmm0, %xmm6
    movapd %xmm3, %xmm0
    mulsd .Lc_eleven(%rip), %xmm0
    addsd %xmm0, %xmm6
    divsd .Lc_six(%rip), %xmm6        # cp1
    movapd %xmm2, %xmm7
    xorpd .Lc_sign(%rip), %xmm7
    movapd %xmm3, %xmm0
    mulsd .Lc_five(%rip), %xmm0
    addsd %xmm0, %xmm7
    movapd %xmm4, %xmm0
    mulsd .Lc_two(%rip), %xmm0
    addsd %xmm0, %xmm7
    divsd .Lc_six(%rip), %xmm7        # cp2
    movapd %xmm3, %xmm8
    mulsd .Lc_two(%rip), %xmm8
    movapd %xmm4, %xmm0
    mulsd .Lc_five(%rip), %xmm0
    addsd %xmm0, %xmm8
    subsd %xmm5, %xmm8
    divsd .Lc_six(%rip), %xmm8        # cp3
    movapd %xmm1, %xmm9
    xorpd .Lc_sign(%rip), %xmm9
    movapd %xmm2, %xmm0
    mulsd .Lc_five(%rip), %xmm0
    addsd %xmm0, %xmm9
    movapd %xmm3, %xmm0
    mulsd .Lc_two(%rip), %xmm0
    addsd %xmm0, %xmm9
    divsd .Lc_six(%rip), %xmm9        # cm1
    movapd %xmm2, %xmm10
    mulsd .Lc_two(%rip), %xmm10
    movapd %xmm3, %xmm0
    mulsd .Lc_five(%rip), %xmm0
    addsd %xmm0, %xmm10
    subsd %xmm4, %xmm10
    divsd .Lc_six(%rip), %xmm10       # cm2
    movapd %xmm3, %xmm11
    mulsd .Lc_eleven(%rip), %xmm11
    movapd %xmm4, %xmm0
    mulsd .Lc_seven(%rip), %xmm0
    subsd %xmm0, %xmm11
    movapd %xmm5, %xmm0
    mulsd .Lc_two(%rip), %xmm0
    addsd %xmm0, %xmm11
    divsd .Lc_six(%rip), %xmm11       # cm3

    # smoothness indicators b1, b2, b3
    movapd %xmm1, %xmm12
    movapd %xmm2, %xmm13
    mulsd .Lc_two(%rip), %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm3, %xmm12               # t = s0 - 2*s1 + s2
    mulsd %xmm12, %xmm12
    mulsd .Lc_13_12(%rip), %xmm12
    movapd %xmm1, %xmm13              # s0
    movapd %xmm2, %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm0                # 4*s1
    subsd %xmm0, %xmm13               # s0 - 4*s1
    movapd %xmm3, %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm3, %xmm0                # 3*s2
    addsd %xmm0, %xmm13               # u
    mulsd %xmm13, %xmm13
    mulsd .Lc_quarter(%rip), %xmm13
    addsd %xmm13, %xmm12              # b1
    movapd %xmm2, %xmm13
    movapd %xmm3, %xmm0
    addsd %xmm0, %xmm0                # 2*s2
    subsd %xmm0, %xmm13
    addsd %xmm4, %xmm13               # t = s1 - 2*s2 + s3
    mulsd %xmm13, %xmm13
    mulsd .Lc_13_12(%rip), %xmm13
    movapd %xmm2, %xmm0
    subsd %xmm4, %xmm0                # u = s1 - s3
    mulsd %xmm0, %xmm0
    mulsd .Lc_quarter(%rip), %xmm0
    addsd %xmm0, %xmm13               # b2
    movapd %xmm3, %xmm0               # s2
    movapd %xmm4, %xmm1               # s3
    addsd %xmm1, %xmm1                # 2*s3
    subsd %xmm1, %xmm0
    addsd %xmm5, %xmm0                # t = s2 - 2*s3 + s4
    mulsd %xmm0, %xmm0
    mulsd .Lc_13_12(%rip), %xmm0
    movapd %xmm3, %xmm1               # s2
    addsd %xmm1, %xmm1
    addsd %xmm3, %xmm1                # 3*s2
    movapd %xmm1, %xmm2
    movapd %xmm4, %xmm1               # s3
    addsd %xmm1, %xmm1
    addsd %xmm1, %xmm1                # 4*s3
    subsd %xmm1, %xmm2                # 3*s2 - 4*s3
    addsd %xmm5, %xmm2                # u = 3*s2 - 4*s3 + s4
    mulsd %xmm2, %xmm2
    mulsd .Lc_quarter(%rip), %xmm2
    addsd %xmm2, %xmm0                # b3

    # weights: b_i = 1 + tau/(b_i + 1e-36), tau = |b1 - b3|
    movapd %xmm0, %xmm1               # b3 kept in xmm1
    movapd %xmm12, %xmm0
    subsd %xmm1, %xmm0
    andpd .Lc_abs(%rip), %xmm0        # tau
    movapd %xmm12, %xmm4
    addsd .Lc_eps36(%rip), %xmm4
    movapd %xmm0, %xmm2
    divsd %xmm4, %xmm2
    addsd .Lc_one(%rip), %xmm2
    movapd %xmm2, %xmm12              # updated b1
    movapd %xmm13, %xmm4
    addsd .Lc_eps36(%rip), %xmm4
    movapd %xmm0, %xmm2
    divsd %xmm4, %xmm2
    addsd .Lc_one(%rip), %xmm2
    movapd %xmm2, %xmm13              # updated b2
    movapd %xmm1, %xmm4
    addsd .Lc_eps36(%rip), %xmm4
    movapd %xmm0, %xmm2
    divsd %xmm4, %xmm2
    addsd .Lc_one(%rip), %xmm2
    movapd %xmm2, %xmm1               # updated b3

    # up = weighted sum of cp candidates (w = 0.1, 0.6, 0.3)
    movapd %xmm12, %xmm0
    mulsd .Lc_tenth(%rip), %xmm0
    movapd %xmm13, %xmm4
    mulsd .Lc_sixty(%rip), %xmm4
    addsd %xmm4, %xmm0
    movapd %xmm1, %xmm4
    mulsd .Lc_threeT(%rip), %xmm4
    addsd %xmm4, %xmm0                # sum
    movapd %xmm12, %xmm4
    mulsd .Lc_tenth(%rip), %xmm4
    divsd %xmm0, %xmm4
    mulsd %xmm6, %xmm4
    movapd %xmm4, %xmm2               # up
    movapd %xmm13, %xmm4
    mulsd .Lc_sixty(%rip), %xmm4
    divsd %xmm0, %xmm4
    mulsd %xmm7, %xmm4
    addsd %xmm4, %xmm2
    movapd %xmm1, %xmm4
    mulsd .Lc_threeT(%rip), %xmm4
    divsd %xmm0, %xmm4
    mulsd %xmm8, %xmm4
    addsd %xmm4, %xmm2                # up
    # um = weighted sum of cm candidates (w = 0.3, 0.6, 0.1)
    movapd %xmm12, %xmm0
    mulsd .Lc_threeT(%rip), %xmm0
    movapd %xmm13, %xmm4
    mulsd .Lc_sixty(%rip), %xmm4
    addsd %xmm4, %xmm0
    movapd %xmm1, %xmm4
    mulsd .Lc_tenth(%rip), %xmm4
    addsd %xmm4, %xmm0                # sum
    movapd %xmm12, %xmm4
    mulsd .Lc_threeT(%rip), %xmm4
    divsd %xmm0, %xmm4
    mulsd %xmm9, %xmm4
    movapd %xmm4, %xmm5               # um
    movapd %xmm13, %xmm4
    mulsd .Lc_sixty(%rip), %xmm4
    divsd %xmm0, %xmm4
    mulsd %xmm10, %xmm4
    addsd %xmm4, %xmm5
    movapd %xmm1, %xmm4
    mulsd .Lc_tenth(%rip), %xmm4
    divsd %xmm0, %xmm4
    mulsd %xmm11, %xmm4
    addsd %xmm4, %xmm5                # um

    # blend with flattening factor
    mulsd %xmm15, %xmm5
    movapd %xmm14, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm5                # um = f*um + (1-f)*s2
    mulsd %xmm15, %xmm2
    movapd %xmm14, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2                # up = f*up + (1-f)*s2
    # monotonicity check: (up - s2)*(s2 - um) <= 0 means um = up = s2
    movapd %xmm2, %xmm4
    subsd %xmm3, %xmm4                # up - s2
    movapd %xmm3, %xmm6
    subsd %xmm5, %xmm6                # s2 - um
    mulsd %xmm6, %xmm4
    comisd .Lc_zero(%rip), %xmm4
    jp    .Lres_keep                  # unordered: condition false
    ja    .Lres_keep                  # product > 0: condition false
    movapd %xmm3, %xmm5
    movapd %xmm3, %xmm2
.Lres_keep:
    movsd %xmm5, 64(%rsp,%r11,8)      # qm[v] = um
    movsd %xmm2, 128(%rsp,%r11,8)     # qp[v] = up
    incl  %r11d
    cmpl  $7, %r11d
    jl    .Lres_v

    # floor reconstructed values
    movsd 448(%rsp), %xmm0            # smalldens
    movsd 64(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae   .Lf1
    movsd %xmm0, 64(%rsp)
.Lf1:
    movsd 456(%rsp), %xmm2            # smallpres
    movsd 96(%rsp), %xmm1
    comisd %xmm2, %xmm1
    jae   .Lf2
    movsd %xmm2, 96(%rsp)
.Lf2:
    movsd 128(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae   .Lf3
    movsd %xmm0, 128(%rsp)
.Lf3:
    movsd 160(%rsp), %xmm1
    comisd %xmm2, %xmm1
    jae   .Lf4
    movsd %xmm2, 160(%rsp)
.Lf4:

    # ---------------- face work, only for c >= 0 ----------------
    testq %rbx, %rbx
    js    .Lskip

    # F = flux + 5*c
    imulq $40, %rbx, %rax
    leaq  (%r12,%rax,1), %r9

    # hll = hybrid && (shock[c] || shock[c+1])
    xorl  %r8d, %r8d
    cmpq  $0, 424(%rsp)
    je    .Lhd
    movq  (%r14,%rbx,8), %rax
    orq   8(%r14,%rbx,8), %rax
    setne %r8b
.Lhd:
    # ---------------- riemann(prevp=L, qm=R, hll, tiny, F) ----------------
    movsd (%rsp), %xmm0
    minsd 64(%rsp), %xmm0
    minsd 32(%rsp), %xmm0
    minsd 96(%rsp), %xmm0             # m = min of densities, pressures
    movsd 440(%rsp), %xmm1            # tiny
    comisd %xmm1, %xmm0
    jb    .Lrfz                       # m < tiny -> zero flux

    # wave speed estimates
    movsd 40(%rsp), %xmm2
    mulsd 32(%rsp), %xmm2
    divsd (%rsp), %xmm2
    sqrtsd %xmm2, %xmm2               # al
    movsd 104(%rsp), %xmm3
    mulsd 96(%rsp), %xmm3
    divsd 64(%rsp), %xmm3
    sqrtsd %xmm3, %xmm3               # ar
    movsd 8(%rsp), %xmm4              # L vx
    movapd %xmm4, %xmm5
    subsd %xmm2, %xmm5                # Lvx - al
    movsd 72(%rsp), %xmm6             # R vx
    movapd %xmm6, %xmm7
    subsd %xmm3, %xmm7                # Rvx - ar
    minsd %xmm7, %xmm5                # sl
    addsd %xmm2, %xmm4                # Lvx + al
    addsd %xmm3, %xmm6                # Rvx + ar
    maxsd %xmm6, %xmm4                # sr
    movsd %xmm5, 464(%rsp)
    movsd %xmm4, 472(%rsp)

    # cons(L) -> ul, phys(L, ul) -> fl
    movsd (%rsp), %xmm8               # L dens
    movsd %xmm8, 192(%rsp)
    movsd 8(%rsp), %xmm9              # L vx
    movsd 16(%rsp), %xmm10            # L vy
    movsd 24(%rsp), %xmm11            # L vz
    movapd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 200(%rsp)
    movapd %xmm8, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 208(%rsp)
    movapd %xmm8, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 216(%rsp)
    mulsd %xmm9, %xmm9
    mulsd %xmm10, %xmm10
    mulsd %xmm11, %xmm11
    addsd %xmm10, %xmm9
    addsd %xmm11, %xmm9
    movsd .Lc_half(%rip), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    addsd 48(%rsp), %xmm0             # + rhoe
    movsd %xmm0, 224(%rsp)
    movsd 8(%rsp), %xmm13             # un = L vx
    movsd 192(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 288(%rsp)
    movsd 200(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    addsd 32(%rsp), %xmm0             # + pressure
    movsd %xmm0, 296(%rsp)
    movsd 208(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 304(%rsp)
    movsd 216(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 312(%rsp)
    movsd 224(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 320(%rsp)
    # cons(R) -> ur, phys(R, ur) -> fr
    movsd 64(%rsp), %xmm8             # R dens
    movsd %xmm8, 240(%rsp)
    movsd 72(%rsp), %xmm9             # R vx
    movsd 80(%rsp), %xmm10            # R vy
    movsd 88(%rsp), %xmm11            # R vz
    movapd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 248(%rsp)
    movapd %xmm8, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 256(%rsp)
    movapd %xmm8, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 264(%rsp)
    mulsd %xmm9, %xmm9
    mulsd %xmm10, %xmm10
    mulsd %xmm11, %xmm11
    addsd %xmm10, %xmm9
    addsd %xmm11, %xmm9
    movsd .Lc_half(%rip), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    addsd 112(%rsp), %xmm0            # + rhoe
    movsd %xmm0, 272(%rsp)
    movsd 72(%rsp), %xmm13            # un = R vx
    movsd 240(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 336(%rsp)
    movsd 248(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)
    movsd 256(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 352(%rsp)
    movsd 264(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 272(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 368(%rsp)

    testl %r8d, %r8d
    jne   .Lrhll
    # exact solver branch: sl >= 0 -> fl, sr < 0 -> fr, else star states
    movsd 464(%rsp), %xmm0            # sl
    comisd .Lc_zero(%rip), %xmm0
    jae   .Lflcp
    movsd 472(%rsp), %xmm0            # sr
    comisd .Lc_zero(%rip), %xmm0
    jb    .Lfrcp
    # contact wave solver
    movsd (%rsp), %xmm6               # L dens
    movsd 464(%rsp), %xmm0
    subsd 8(%rsp), %xmm0              # sl - Lvx
    mulsd %xmm6, %xmm0                # lm
    movsd 64(%rsp), %xmm7             # R dens
    movsd 472(%rsp), %xmm1
    subsd 72(%rsp), %xmm1             # sr - Rvx
    mulsd %xmm7, %xmm1                # rm
    movapd %xmm1, %xmm2
    mulsd 72(%rsp), %xmm2             # rm * Rvx
    movapd %xmm0, %xmm3
    mulsd 8(%rsp), %xmm3              # lm * Lvx
    subsd %xmm3, %xmm2
    addsd 32(%rsp), %xmm2             # + L pressure
    subsd 96(%rsp), %xmm2             # - R pressure
    movapd %xmm1, %xmm3
    subsd %xmm0, %xmm3                # rm - lm
    divsd %xmm3, %xmm2                # contact
    movapd %xmm2, %xmm3
    subsd 8(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    addsd 32(%rsp), %xmm3             # pstar
    comisd .Lc_zero(%rip), %xmm2
    jb    .Lcneg
.Lcpos:
    # star(L) region
    movsd 464(%rsp), %xmm4            # sl
    movapd %xmm4, %xmm5
    subsd 8(%rsp), %xmm4              # numer = sl - Lvx
    subsd %xmm2, %xmm5                # denom = sl - contact
    movsd (%rsp), %xmm0
    mulsd %xmm4, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 384(%rsp)            # us[0]
    movsd 208(%rsp), %xmm0            # ul[2]
    mulsd %xmm4, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 400(%rsp)            # us[2]
    movsd 216(%rsp), %xmm0            # ul[3]
    mulsd %xmm4, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 408(%rsp)            # us[3]
    movsd 384(%rsp), %xmm0            # us[0]
    mulsd %xmm2, %xmm0
    movsd %xmm0, 392(%rsp)            # us[1] = us[0]*contact
    movsd 224(%rsp), %xmm0            # ul[4]
    mulsd %xmm4, %xmm0
    movapd %xmm3, %xmm1
    mulsd %xmm2, %xmm1                # pstar * contact
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1              # pressure * un
    subsd %xmm1, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 416(%rsp)            # us[4]
    # F = fl + sl*(us - ul)
    movsd 464(%rsp), %xmm6            # sl
    xorl  %r11d, %r11d
.Lrlp:
    movsd 384(%rsp,%r11,8), %xmm0
    subsd 192(%rsp,%r11,8), %xmm0
    mulsd %xmm6, %xmm0
    addsd 288(%rsp,%r11,8), %xmm0
    movsd %xmm0, (%r9,%r11,8)
    incl  %r11d
    cmpl  $5, %r11d
    jl    .Lrlp
    jmp   .Lrdone
.Lcneg:
    # star(R) region
    movsd 472(%rsp), %xmm4            # sr
    movapd %xmm4, %xmm5
    subsd 72(%rsp), %xmm4             # numer = sr - Rvx
    subsd %xmm2, %xmm5                # denom = sr - contact
    movsd 64(%rsp), %xmm0
    mulsd %xmm4, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 384(%rsp)            # us[0]
    movsd 256(%rsp), %xmm0            # ur[2]
    mulsd %xmm4, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 400(%rsp)            # us[2]
    movsd 264(%rsp), %xmm0            # ur[3]
    mulsd %xmm4, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 408(%rsp)            # us[3]
    movsd 384(%rsp), %xmm0            # us[0]
    mulsd %xmm2, %xmm0
    movsd %xmm0, 392(%rsp)            # us[1] = us[0]*contact
    movsd 272(%rsp), %xmm0            # ur[4]
    mulsd %xmm4, %xmm0
    movapd %xmm3, %xmm1
    mulsd %xmm2, %xmm1                # pstar * contact
    addsd %xmm1, %xmm0
    movsd 96(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 416(%rsp)            # us[4]
    # F = fr + sr*(us - ur)
    movsd 472(%rsp), %xmm6            # sr
    xorl  %r11d, %r11d
.Lrlp2:
    movsd 384(%rsp,%r11,8), %xmm0
    subsd 240(%rsp,%r11,8), %xmm0
    mulsd %xmm6, %xmm0
    addsd 336(%rsp,%r11,8), %xmm0
    movsd %xmm0, (%r9,%r11,8)
    incl  %r11d
    cmpl  $5, %r11d
    jl    .Lrlp2
    jmp   .Lrdone
.Lflcp:
    # F = fl
    movups 288(%rsp), %xmm0
    movups 304(%rsp), %xmm1
    movsd  320(%rsp), %xmm2
    movups %xmm0, (%r9)
    movups %xmm1, 16(%r9)
    movsd  %xmm2, 32(%r9)
    jmp   .Lrdone
.Lfrcp:
    # F = fr
    movups 336(%rsp), %xmm0
    movups 352(%rsp), %xmm1
    movsd  368(%rsp), %xmm2
    movups %xmm0, (%r9)
    movups %xmm1, 16(%r9)
    movsd  %xmm2, 32(%r9)
    jmp   .Lrdone
.Lrhll:
    movsd 464(%rsp), %xmm0            # sl
    comisd .Lc_zero(%rip), %xmm0
    ja    .Lflcp
    movsd 472(%rsp), %xmm0            # sr
    comisd .Lc_zero(%rip), %xmm0
    jb    .Lfrcp
    # F = (sr*fl - sl*fr + sr*sl*(ur - ul)) / (sr - sl)
    movsd 464(%rsp), %xmm5            # sl
    movsd 472(%rsp), %xmm2            # sr
    movapd %xmm2, %xmm0
    subsd %xmm5, %xmm0                # denominator
    movapd %xmm2, %xmm4
    mulsd %xmm5, %xmm4                # sr*sl
    xorl  %r11d, %r11d
.Lrhll_loop:
    movsd 288(%rsp,%r11,8), %xmm1     # fl[v]
    mulsd %xmm2, %xmm1
    movsd 336(%rsp,%r11,8), %xmm6     # fr[v]
    mulsd %xmm5, %xmm6
    subsd %xmm6, %xmm1
    movsd 240(%rsp,%r11,8), %xmm6     # ur[v]
    subsd 192(%rsp,%r11,8), %xmm6     # ur - ul
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%r11,8)
    incl  %r11d
    cmpl  $5, %r11d
    jl    .Lrhll_loop
    jmp   .Lrdone
.Lrfz:
    # flux set to zero for this face (viscosity is still applied after)
    pxor  %xmm2, %xmm2
    movsd %xmm2, (%r9)
    movsd %xmm2, 8(%r9)
    movsd %xmm2, 16(%r9)
    movsd %xmm2, 24(%r9)
    movsd %xmm2, 32(%r9)
.Lrdone:
    # ---------------- artificial viscosity ----------------
    movq  432(%rsp), %rax
    testq %rax, %rax
    jz    .Lnovisc
    # d = Q(c-1,VX) - Q(c,VX); nu = cvisc * max(d, 0)
    movsd -48(%r10), %xmm0
    subsd 8(%r10), %xmm0
    maxsd .Lc_zero(%rip), %xmm0
    mulsd 432(%rsp), %xmm0            # nu
    # cons(Q(c-1)) -> ua
    movsd -56(%r10), %xmm1
    movsd %xmm1, 192(%rsp)
    movsd -48(%r10), %xmm2
    movsd -40(%r10), %xmm3
    movsd -32(%r10), %xmm4
    movapd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 200(%rsp)
    movapd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 208(%rsp)
    movapd %xmm1, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 216(%rsp)
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    mulsd %xmm4, %xmm4
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2
    movsd .Lc_half(%rip), %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    addsd -8(%r10), %xmm5             # + rhoe
    movsd %xmm5, 224(%rsp)
    # cons(Q(c)) -> ub
    movsd (%r10), %xmm1
    movsd %xmm1, 240(%rsp)
    movsd 8(%r10), %xmm2
    movsd 16(%r10), %xmm3
    movsd 24(%r10), %xmm4
    movapd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 248(%rsp)
    movapd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 256(%rsp)
    movapd %xmm1, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 264(%rsp)
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    mulsd %xmm4, %xmm4
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2
    movsd .Lc_half(%rip), %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    addsd 48(%r10), %xmm5
    movsd %xmm5, 272(%rsp)
    # F[v] += nu * (ua[v] - ub[v])
    xorl  %r11d, %r11d
.Lvisc:
    movsd 192(%rsp,%r11,8), %xmm1
    subsd 240(%rsp,%r11,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r9,%r11,8), %xmm1
    movsd %xmm1, (%r9,%r11,8)
    incl  %r11d
    cmpl  $5, %r11d
    jl    .Lvisc
.Lnovisc:
.Lskip:
    # ---------------- prevp = qp ----------------
    movups 128(%rsp), %xmm0
    movups 144(%rsp), %xmm1
    movsd  160(%rsp), %xmm2
    movups 168(%rsp), %xmm3
    movups %xmm0, (%rsp)
    movups %xmm1, 16(%rsp)
    movsd  %xmm2, 32(%rsp)
    movups %xmm3, 40(%rsp)

    incq  %rbx
    cmpq  %r15, %rbx
    jle   .Lloop

    addq  $488, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
    .size ni_faceflux, . - ni_faceflux

    .section .rodata
    .align 16
.Lc_abs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lc_sign:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
.Lc_zero:
    .double 0.0
.Lc_one:
    .double 1.0
.Lc_half:
    .double 0.5
.Lc_quarter:
    .double 0.25
.Lc_tenth:
    .double 0.1
.Lc_sixty:
    .double 0.6
.Lc_threeT:
    .double 0.3
.Lc_p85:
    .double 0.85
.Lc_p75:
    .double 0.75
.Lc_two:
    .double 2.0
.Lc_five:
    .double 5.0
.Lc_six:
    .double 6.0
.Lc_seven:
    .double 7.0
.Lc_eleven:
    .double 11.0
.Lc_13_12:
    .double 1.0833333333333333
.Lc_eps99:
    .double 1.0e-99
.Lc_eps36:
    .double 1.0e-36
