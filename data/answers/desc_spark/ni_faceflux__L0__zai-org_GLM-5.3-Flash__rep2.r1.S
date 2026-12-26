#--------------------------------------------------------------------------
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux);
#
# System V AMD64 arguments:
#   integer : rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
#   double  : xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
#
# Internal register map:
#   rdi = n            rdx = shock        rcx = hybrid
#   r9  = &Q(c,0)      r10 = flux+40*c    r11 = c        rax = scratch
#   xmm12 = tiny  xmm13 = smalldens  xmm14 = smallpres  xmm15 = cvisc
#
# Stack frame (512 bytes), offsets:
#   0   prevp[7]     56   qm[7]      112  qp[7]
#   168 b1  176 b2  184 b3  192 tau
#   200 ul[5]  240 ur[5]  280 fl[5]  320 fr[5]  360 us[5]
#   400 ua[5]  440 ub[5]
#   480 f   488 (1-f)
#--------------------------------------------------------------------------
    .text
    .globl  ni_faceflux
    .type   ni_faceflux, @function
    .p2align 4
ni_faceflux:
    subq    $512, %rsp
    movq    $-1, %r11
    leaq    112(%rsi), %r9              # r9 = &Q(-1,0) = q + 56*(-1) + 168
    leaq    -40(%r8), %r10              # r10 = flux + 40*(-1)
    movapd  %xmm0, %xmm12               # tiny
    movapd  %xmm1, %xmm13               # smalldens
    movapd  %xmm2, %xmm14               # smallpres
    movapd  %xmm3, %xmm15               # cvisc
.Lloop:
#--------------------------------------------------------------------
# flattening(q, c)
#   f = 1.0 by default; only if Q(c+1,VELX) < Q(c,VELX) may f become
#   min(max(a, fz), 1).  The skip path MUST yield exactly 1.0.
#--------------------------------------------------------------------
    movsd   88(%r9), %xmm0              # Q(c+1,PRES)
    subsd   -24(%r9), %xmm0             # - Q(c-1,PRES)
    andpd   .LABSM(%rip), %xmm0         # |dp|
    movapd  %xmm0, %xmm4                # save |dp| for z
    movsd   144(%r9), %xmm1             # Q(c+2,PRES)
    subsd   -80(%r9), %xmm1             # - Q(c-2,PRES)
    andpd   .LABSM(%rip), %xmm1         # |dp2|
    movsd   .LE99(%rip), %xmm2
    maxsd   %xmm1, %xmm2                # max(|dp2|, 1e-99)
    divsd   %xmm2, %xmm0                # b
    movsd   .LP85(%rip), %xmm5
    subsd   %xmm0, %xmm5                # 0.85 - b
    divsd   .LP10(%rip), %xmm5          # / 0.10
    minsd   .LONE(%rip), %xmm5
    maxsd   .LZERO(%rip), %xmm5         # clamp a to [0,1]
    movsd   40(%r9), %xmm2              # gamc
    mulsd   32(%r9), %xmm2              # * pres
    movsd   %xmm4, %xmm6
    divsd   %xmm2, %xmm6                # z = |dp| / (gamc*pres)
    movsd   64(%r9), %xmm3              # vx[c+1]
    ucomisd 8(%r9), %xmm3               # cmp with vx[c]
    jae     .Lflatone                   # vx[c+1] >= vx[c]  ->  f = 1.0
    movsd   .LP75(%rip), %xmm3
    subsd   %xmm6, %xmm3                # 0.75 - z
    divsd   .LP50(%rip), %xmm3          # / 0.50
    minsd   .LONE(%rip), %xmm3          # clamp fz <= 1
    maxsd   %xmm3, %xmm5                # f = max(a, fz)
    jmp     .Lflatdone
.Lflatone:
    movsd   .LONE(%rip), %xmm5          # f = 1.0
.Lflatdone:
    minsd   .LONE(%rip), %xmm5          # final clamp f <= 1
    movsd   %xmm5, 480(%rsp)            # store f
    movsd   .LONE(%rip), %xmm4
    subsd   %xmm5, %xmm4
    movsd   %xmm4, 488(%rsp)            # store 1 - f
#--------------------------------------------------------------------
# reconstruct(q, c, f, ..., qm, qp)  : v loop, rax = v
#--------------------------------------------------------------------
    xorl    %eax, %eax
.Lrec:
    movsd   -112(%r9,%rax,8), %xmm0     # s0 = Q(c-2,v)
    movsd   -56(%r9,%rax,8), %xmm1      # s1 = Q(c-1,v)
    movsd   (%r9,%rax,8), %xmm2         # s2 = Q(c,v)
    movsd   56(%r9,%rax,8), %xmm3       # s3 = Q(c+1,v)
    movsd   112(%r9,%rax,8), %xmm4      # s4 = Q(c+2,v)
    # --- b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2 ---
    movsd   %xmm1, %xmm5
    mulsd   .LTWO(%rip), %xmm5
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6                # t
    mulsd   %xmm6, %xmm6
    mulsd   .LC1312(%rip), %xmm6
    movsd   %xmm1, %xmm5
    mulsd   .LFOUR(%rip), %xmm5
    movsd   %xmm0, %xmm7
    subsd   %xmm5, %xmm7
    movsd   %xmm2, %xmm5
    mulsd   .LTHREE(%rip), %xmm5
    addsd   %xmm5, %xmm7                # u
    mulsd   %xmm7, %xmm7
    mulsd   .LQUART(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 168(%rsp)            # b1
    # --- b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2 ---
    movsd   %xmm2, %xmm5
    mulsd   .LTWO(%rip), %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC1312(%rip), %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7                # u
    mulsd   %xmm7, %xmm7
    mulsd   .LQUART(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 176(%rsp)            # b2
    # --- b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2 ---
    movsd   %xmm3, %xmm5
    mulsd   .LTWO(%rip), %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC1312(%rip), %xmm6
    movsd   %xmm2, %xmm5
    mulsd   .LTHREE(%rip), %xmm5
    movsd   %xmm3, %xmm7
    mulsd   .LFOUR(%rip), %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm4, %xmm5                # u
    mulsd   %xmm5, %xmm5
    mulsd   .LQUART(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 184(%rsp)            # b3
    # --- tau = |b1 - b3| ; b_i = 1 + tau/(b_i + 1e-36) ---
    movsd   168(%rsp), %xmm5
    subsd   184(%rsp), %xmm5
    andpd   .LABSM(%rip), %xmm5
    movsd   %xmm5, 192(%rsp)            # tau
    movsd   168(%rsp), %xmm5
    addsd   .LE36(%rip), %xmm5
    movsd   192(%rsp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .LONE(%rip), %xmm6
    movsd   %xmm6, 168(%rsp)
    movsd   176(%rsp), %xmm5
    addsd   .LE36(%rip), %xmm5
    movsd   192(%rsp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .LONE(%rip), %xmm6
    movsd   %xmm6, 176(%rsp)
    movsd   184(%rsp), %xmm5
    addsd   .LE36(%rip), %xmm5
    movsd   192(%rsp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .LONE(%rip), %xmm6
    movsd   %xmm6, 184(%rsp)
    # --- candidate polynomials (s0..s4 in xmm0..4 kept alive) ---
    movsd   %xmm0, %xmm5                # 2*s0
    mulsd   .LTWO(%rip), %xmm5
    movsd   %xmm1, %xmm11               # -7*s1
    mulsd   .LSEVEN(%rip), %xmm11
    subsd   %xmm11, %xmm5
    movsd   %xmm2, %xmm11               # +11*s2
    mulsd   .LELEVEN(%rip), %xmm11
    addsd   %xmm11, %xmm5
    divsd   .LSIX(%rip), %xmm5          # cp1
    movsd   %xmm2, %xmm6                # 5*s2
    mulsd   .LFIVE(%rip), %xmm6
    subsd   %xmm1, %xmm6                # -s1
    movsd   %xmm3, %xmm11               # +2*s3
    mulsd   .LTWO(%rip), %xmm11
    addsd   %xmm11, %xmm6
    divsd   .LSIX(%rip), %xmm6          # cp2
    movsd   %xmm2, %xmm7                # 2*s2
    mulsd   .LTWO(%rip), %xmm7
    movsd   %xmm3, %xmm11               # +5*s3
    mulsd   .LFIVE(%rip), %xmm11
    addsd   %xmm11, %xmm7
    subsd   %xmm4, %xmm7                # -s4
    divsd   .LSIX(%rip), %xmm7          # cp3
    movsd   %xmm1, %xmm8                # 5*s1
    mulsd   .LFIVE(%rip), %xmm8
    subsd   %xmm0, %xmm8                # -s0
    movsd   %xmm2, %xmm11               # +2*s2
    mulsd   .LTWO(%rip), %xmm11
    addsd   %xmm11, %xmm8
    divsd   .LSIX(%rip), %xmm8          # cm1
    movsd   %xmm2, %xmm9                # 5*s2
    mulsd   .LFIVE(%rip), %xmm9
    movsd   %xmm1, %xmm11               # +2*s1
    mulsd   .LTWO(%rip), %xmm11
    addsd   %xmm11, %xmm9
    subsd   %xmm3, %xmm9                # -s3
    divsd   .LSIX(%rip), %xmm9          # cm2
    movsd   %xmm2, %xmm10               # 11*s2
    mulsd   .LELEVEN(%rip), %xmm10
    movsd   %xmm3, %xmm11               # -7*s3
    mulsd   .LSEVEN(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11               # +2*s4
    mulsd   .LTWO(%rip), %xmm11
    addsd   %xmm11, %xmm10
    divsd   .LSIX(%rip), %xmm10         # cm3
    # --- up = (0.1*b1/sum)*cp1 + (0.6*b2/sum)*cp2 + (0.3*b3/sum)*cp3 ---
    movsd   168(%rsp), %xmm0
    mulsd   .LP10(%rip), %xmm0          # w1
    movsd   176(%rsp), %xmm1
    mulsd   .LP60(%rip), %xmm1          # w2
    movsd   184(%rsp), %xmm3
    mulsd   .LP30(%rip), %xmm3          # w3   (s3 dead)
    movsd   %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm3, %xmm4                # sum
    movsd   %xmm0, %xmm11
    divsd   %xmm4, %xmm11
    mulsd   %xmm5, %xmm11               # (w1/sum)*cp1
    movsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm11               # + (w2/sum)*cp2
    movsd   %xmm3, %xmm0
    divsd   %xmm4, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   %xmm0, %xmm11               # + (w3/sum)*cp3 = up
    # --- um = (0.3*b1/sum)*cm1 + (0.6*b2/sum)*cm2 + (0.1*b3/sum)*cm3 ---
    movsd   168(%rsp), %xmm0
    mulsd   .LP30(%rip), %xmm0          # w1'
    movsd   176(%rsp), %xmm1
    mulsd   .LP60(%rip), %xmm1          # w2'
    movsd   184(%rsp), %xmm3
    mulsd   .LP10(%rip), %xmm3          # w3'
    movsd   %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm3, %xmm4                # sum'
    movsd   %xmm0, %xmm5
    divsd   %xmm4, %xmm5
    mulsd   %xmm8, %xmm5                # (w1'/sum')*cm1
    movsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   %xmm0, %xmm5                # + (w2'/sum')*cm2
    movsd   %xmm3, %xmm0
    divsd   %xmm4, %xmm0
    mulsd   %xmm10, %xmm0
    addsd   %xmm0, %xmm5                # = um
    # --- limiter blend with f ---
    movsd   480(%rsp), %xmm0            # f
    movsd   488(%rsp), %xmm1            # 1 - f
    mulsd   %xmm0, %xmm5                # f*um
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3                # (1-f)*s2
    addsd   %xmm3, %xmm5                # um
    mulsd   %xmm0, %xmm11               # f*up
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm11               # up
    movsd   %xmm11, %xmm3
    subsd   %xmm2, %xmm3                # up - s2
    movsd   %xmm2, %xmm4
    subsd   %xmm5, %xmm4                # s2 - um
    mulsd   %xmm4, %xmm3
    ucomisd .LZERO(%rip), %xmm3
    ja      .Lrecstore                  # product > 0 -> keep
    movapd  %xmm2, %xmm5
    movapd  %xmm2, %xmm11               # um = up = s2
.Lrecstore:
    movsd   %xmm5, 56(%rsp,%rax,8)      # qm[v] = um
    movsd   %xmm11, 112(%rsp,%rax,8)    # qp[v] = up
    incl    %eax
    cmpl    $7, %eax
    jl      .Lrec
    # --- floor density / pressure ---
    movsd   56(%rsp), %xmm0
    maxsd   %xmm13, %xmm0
    movsd   %xmm0, 56(%rsp)
    movsd   88(%rsp), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 88(%rsp)
    movsd   112(%rsp), %xmm0
    maxsd   %xmm13, %xmm0
    movsd   %xmm0, 112(%rsp)
    movsd   144(%rsp), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 144(%rsp)
#---------------- face flux: only for c >= 0 ----------------
    testq   %r11, %r11
    js      .Lnoface
    # --- min(L.dens, R.dens, L.pres, R.pres) < tiny ? ---
    movsd   (%rsp), %xmm0               # L.DENS = prevp[0]
    minsd   56(%rsp), %xmm0             # R.DENS = qm[0]
    minsd   32(%rsp), %xmm0             # L.PRES
    minsd   88(%rsp), %xmm0             # R.PRES
    ucomisd %xmm12, %xmm0
    jb      .LzeroF
    # --- wave speeds ---
    movsd   40(%rsp), %xmm0             # L.GAMC
    mulsd   32(%rsp), %xmm0             # * L.PRES
    divsd   (%rsp), %xmm0               # / L.DENS
    sqrtsd  %xmm0, %xmm0                # al
    movsd   96(%rsp), %xmm1             # R.GAMC
    mulsd   88(%rsp), %xmm1
    divsd   56(%rsp), %xmm1
    sqrtsd  %xmm1, %xmm1                # ar
    movsd   8(%rsp), %xmm2              # L.VELX
    subsd   %xmm0, %xmm2                # L.VELX - al
    movsd   64(%rsp), %xmm5             # R.VELX
    subsd   %xmm1, %xmm5                # R.VELX - ar
    minsd   %xmm5, %xmm2                # sl (xmm2)
    movsd   8(%rsp), %xmm4
    addsd   %xmm0, %xmm4                # L.VELX + al
    movsd   64(%rsp), %xmm3
    addsd   %xmm1, %xmm3                # R.VELX + ar
    maxsd   %xmm3, %xmm4                # sr (xmm4)
    # --- cons(prevp) -> ul ---
    movsd   (%rsp), %xmm5
    movsd   %xmm5, 200(%rsp)            # ul[0]
    movsd   8(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 208(%rsp)            # ul[1]
    movsd   16(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 216(%rsp)            # ul[2]
    movsd   24(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 224(%rsp)            # ul[3]
    movsd   8(%rsp), %xmm6
    mulsd   %xmm6, %xmm6                # vx^2
    movsd   16(%rsp), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movsd   24(%rsp), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6                # sum v^2
    movsd   %xmm5, %xmm7
    mulsd   .LHALF(%rip), %xmm7         # 0.5*D
    mulsd   %xmm6, %xmm7
    addsd   48(%rsp), %xmm7             # + L.RHOE
    movsd   %xmm7, 232(%rsp)            # ul[4]
    # --- cons(qm) -> ur ---
    movsd   56(%rsp), %xmm5
    movsd   %xmm5, 240(%rsp)            # ur[0]
    movsd   64(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 248(%rsp)            # ur[1]
    movsd   72(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 256(%rsp)            # ur[2]
    movsd   80(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 264(%rsp)            # ur[3]
    movsd   64(%rsp), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   72(%rsp), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movsd   80(%rsp), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm5, %xmm7
    mulsd   .LHALF(%rip), %xmm7
    mulsd   %xmm6, %xmm7
    addsd   104(%rsp), %xmm7
    movsd   %xmm7, 272(%rsp)            # ur[4]
    # --- phys(prevp, ul) -> fl ---
    movsd   8(%rsp), %xmm5              # un
    movsd   200(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 280(%rsp)            # fl[0]
    movsd   208(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 288(%rsp)            # fl[1]
    movsd   216(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 296(%rsp)            # fl[2]
    movsd   224(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 304(%rsp)            # fl[3]
    movsd   232(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 312(%rsp)            # fl[4]
    movsd   288(%rsp), %xmm6
    addsd   32(%rsp), %xmm6             # + L.PRES
    movsd   %xmm6, 288(%rsp)
    movsd   232(%rsp), %xmm6
    addsd   32(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 312(%rsp)            # (u4+P)*un
    # --- phys(qm, ur) -> fr ---
    movsd   64(%rsp), %xmm5             # un
    movsd   240(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 320(%rsp)            # fr[0]
    movsd   248(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 328(%rsp)            # fr[1]
    movsd   256(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 336(%rsp)            # fr[2]
    movsd   264(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 344(%rsp)            # fr[3]
    movsd   272(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 352(%rsp)            # fr[4]
    movsd   328(%rsp), %xmm6
    addsd   88(%rsp), %xmm6
    movsd   %xmm6, 328(%rsp)
    movsd   272(%rsp), %xmm6
    addsd   88(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 352(%rsp)
    # --- hll = hybrid && (shock[c] || shock[c+1]) ---
    movq    (%rdx,%r11,8), %rax
    orq     8(%rdx,%r11,8), %rax
    testq   %rax, %rax
    jz      .Lexsel
    testq   %rcx, %rcx
    jz      .Lexsel
    # ----- HLL branch -----
    ucomisd .LZERO(%rip), %xmm2         # sl > 0 ?
    ja      .Lcopyfl
    ucomisd .LZERO(%rip), %xmm4         # sr < 0 ?
    jb      .Lcopyfr
    movsd   %xmm4, %xmm5
    subsd   %xmm2, %xmm5                # denom = sr - sl
    movsd   %xmm4, %xmm0
    mulsd   %xmm2, %xmm0                # hoist sr*sl
    xorl    %eax, %eax
.Lhllloop:
    movsd   280(%rsp,%rax,8), %xmm6     # fl[v]
    mulsd   %xmm4, %xmm6                # sr*fl[v]
    movsd   320(%rsp,%rax,8), %xmm7     # fr[v]
    mulsd   %xmm2, %xmm7                # sl*fr[v]
    subsd   %xmm7, %xmm6
    movsd   240(%rsp,%rax,8), %xmm8     # ur[v]
    subsd   200(%rsp,%rax,8), %xmm8     # - ul[v]
    mulsd   %xmm0, %xmm8                # * (sr*sl)
    addsd   %xmm8, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, (%r10,%rax,8)
    incl    %eax
    cmpl    $5, %eax
    jl      .Lhllloop
    jmp     .Lcvisc
    # ----- exact (Roe-type star) branch -----
.Lexsel:
    ucomisd .LZERO(%rip), %xmm2         # sl >= 0 ?
    jae     .Lcopyfl
    ucomisd .LZERO(%rip), %xmm4         # sr < 0 ?
    jb      .Lcopyfr
    movsd   %xmm2, %xmm0
    subsd   8(%rsp), %xmm0              # sl - L.VELX
    mulsd   (%rsp), %xmm0               # lm
    movsd   %xmm4, %xmm1
    subsd   64(%rsp), %xmm1             # sr - R.VELX
    mulsd   56(%rsp), %xmm1             # rm
    movsd   %xmm1, %xmm5
    mulsd   64(%rsp), %xmm5             # rm*R.VELX
    movsd   %xmm0, %xmm6
    mulsd   8(%rsp), %xmm6              # lm*L.VELX
    subsd   %xmm6, %xmm5
    addsd   32(%rsp), %xmm5             # + L.PRES
    subsd   88(%rsp), %xmm5             # - R.PRES
    movsd   %xmm1, %xmm6
    subsd   %xmm0, %xmm6                # rm - lm
    divsd   %xmm6, %xmm5                # contact (xmm5)
    movsd   %xmm5, %xmm7
    subsd   8(%rsp), %xmm7              # contact - L.VELX
    mulsd   %xmm0, %xmm7                # * lm
    addsd   32(%rsp), %xmm7             # pstar (xmm7)
    ucomisd .LZERO(%rip), %xmm5         # contact >= 0 ?
    jae     .LstarL
.LstarR:
    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6                # denom = sr - contact
    movsd   %xmm4, %xmm0
    subsd   64(%rsp), %xmm0             # numer = sr - R.VELX
    movsd   %xmm0, %xmm1
    mulsd   56(%rsp), %xmm1             # * R.DENS
    divsd   %xmm6, %xmm1
    movsd   %xmm1, 360(%rsp)            # us[0]
    movsd   %xmm0, %xmm1
    mulsd   256(%rsp), %xmm1            # * ur[2]
    divsd   %xmm6, %xmm1
    movsd   %xmm1, 376(%rsp)            # us[2]
    movsd   %xmm0, %xmm1
    mulsd   264(%rsp), %xmm1            # * ur[3]
    divsd   %xmm6, %xmm1
    movsd   %xmm1, 384(%rsp)            # us[3]
    movsd   %xmm5, %xmm1
    mulsd   360(%rsp), %xmm1            # us[0]*contact
    movsd   %xmm1, 368(%rsp)            # us[1]
    movsd   272(%rsp), %xmm1            # ur[4]
    mulsd   %xmm0, %xmm1                # * numer
    movsd   %xmm7, %xmm3
    mulsd   %xmm5, %xmm3                # pstar*contact
    addsd   %xmm3, %xmm1
    movsd   88(%rsp), %xmm3             # R.PRES
    mulsd   64(%rsp), %xmm3             # * un
    subsd   %xmm3, %xmm1
    divsd   %xmm6, %xmm1
    movsd   %xmm1, 392(%rsp)            # us[4]
    xorl    %eax, %eax
.LstarRloop:
    movsd   360(%rsp,%rax,8), %xmm1     # us[v]
    subsd   240(%rsp,%rax,8), %xmm1     # - ur[v]
    mulsd   %xmm4, %xmm1                # * sr
    addsd   320(%rsp,%rax,8), %xmm1     # + fr[v]
    movsd   %xmm1, (%r10,%rax,8)
    incl    %eax
    cmpl    $5, %eax
    jl      .LstarRloop
    jmp     .Lcvisc
.LstarL:
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6                # denom = sl - contact
    movsd   %xmm2, %xmm0
    subsd   8(%rsp), %xmm0              # numer = sl - L.VELX
    movsd   %xmm0, %xmm1
    mulsd   (%rsp), %xmm1               # * L.DENS
    divsd   %xmm6, %xmm1
    movsd   %xmm1, 360(%rsp)            # us[0]
    movsd   %xmm0, %xmm1
    mulsd   216(%rsp), %xmm1            # * ul[2]
    divsd   %xmm6, %xmm1
    movsd   %xmm1, 376(%rsp)            # us[2]
    movsd   %xmm0, %xmm1
    mulsd   224(%rsp), %xmm1            # * ul[3]
    divsd   %xmm6, %xmm1
    movsd   %xmm1, 384(%rsp)            # us[3]
    movsd   %xmm5, %xmm1
    mulsd   360(%rsp), %xmm1
    movsd   %xmm1, 368(%rsp)            # us[1]
    movsd   232(%rsp), %xmm1            # ul[4]
    mulsd   %xmm0, %xmm1
    movsd   %xmm7, %xmm3
    mulsd   %xmm5, %xmm3                # pstar*contact
    addsd   %xmm3, %xmm1
    movsd   32(%rsp), %xmm3             # L.PRES
    mulsd   8(%rsp), %xmm3              # * un
    subsd   %xmm3, %xmm1
    divsd   %xmm6, %xmm1
    movsd   %xmm1, 392(%rsp)            # us[4]
    xorl    %eax, %eax
.LstarLloop:
    movsd   360(%rsp,%rax,8), %xmm1     # us[v]
    subsd   200(%rsp,%rax,8), %xmm1     # - ul[v]
    mulsd   %xmm2, %xmm1                # * sl
    addsd   280(%rsp,%rax,8), %xmm1     # + fl[v]
    movsd   %xmm1, (%r10,%rax,8)
    incl    %eax
    cmpl    $5, %eax
    jl      .LstarLloop
    jmp     .Lcvisc
.Lcopyfl:
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, (%r10)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 8(%r10)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 16(%r10)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 24(%r10)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 32(%r10)
    jmp     .Lcvisc
.Lcopyfr:
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, (%r10)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 8(%r10)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 16(%r10)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 24(%r10)
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 32(%r10)
    jmp     .Lcvisc
.LzeroF:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, (%r10)
    movsd   %xmm0, 8(%r10)
    movsd   %xmm0, 16(%r10)
    movsd   %xmm0, 24(%r10)
    movsd   %xmm0, 32(%r10)
#---------------- quadratic artificial viscosity ----------------
.Lcvisc:
    pxor    %xmm5, %xmm5
    ucomisd %xmm5, %xmm15
    je      .Lnoface                    # cvisc == 0
    movsd   -48(%r9), %xmm5             # a[VELX]  (cell c-1)
    subsd   8(%r9), %xmm5               # - b[VELX] (cell c)  => d
    pxor    %xmm6, %xmm6
    maxsd   %xmm6, %xmm5                # max(d, 0)
    mulsd   %xmm15, %xmm5               # nu
    # ua = cons(cell c-1)  (base r9-56)
    movsd   -56(%r9), %xmm0
    movsd   %xmm0, 400(%rsp)
    movsd   -48(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 408(%rsp)
    movsd   -40(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 416(%rsp)
    movsd   -32(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 424(%rsp)
    movsd   -48(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   -40(%r9), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -32(%r9), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm2
    mulsd   .LHALF(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   -8(%r9), %xmm2              # + RHOE
    movsd   %xmm2, 432(%rsp)
    # ub = cons(cell c)  (base r9)
    movsd   (%r9), %xmm0
    movsd   %xmm0, 440(%rsp)
    movsd   8(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 448(%rsp)
    movsd   16(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 456(%rsp)
    movsd   24(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 464(%rsp)
    movsd   8(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%r9), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%r9), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm2
    mulsd   .LHALF(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   48(%r9), %xmm2
    movsd   %xmm2, 472(%rsp)
    xorl    %eax, %eax
.Lviscloop:
    movsd   400(%rsp,%rax,8), %xmm0     # ua[v]
    subsd   440(%rsp,%rax,8), %xmm0     # - ub[v]
    mulsd   %xmm5, %xmm0                # * nu
    addsd   (%r10,%rax,8), %xmm0        # + F[v]
    movsd   %xmm0, (%r10,%rax,8)
    incl    %eax
    cmpl    $5, %eax
    jl      .Lviscloop
.Lnoface:
    # ------- prevp[v] = qp[v] -------
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, (%rsp)
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 8(%rsp)
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 32(%rsp)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 40(%rsp)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 48(%rsp)
    incq    %r11                        # c++
    addq    $56, %r9                    # pc = &Q(c,0)
    addq    $40, %r10                   # flux + 40*c
    cmpq    %rdi, %r11
    jle     .Lloop
    addq    $512, %rsp
    ret
    .size   ni_faceflux, . - ni_faceflux

#--------------------------------------------------------------------------
# constant pool
#--------------------------------------------------------------------------
    .section .rodata
    .align 16
.LABSM:   .quad 0x7fffffffffffffff
          .quad 0x7fffffffffffffff
.LZERO:   .double 0.0
.LONE:    .double 1.0
.LTWO:    .double 2.0
.LTHREE:  .double 3.0
.LFOUR:   .double 4.0
.LFIVE:   .double 5.0
.LSIX:    .double 6.0
.LSEVEN:  .double 7.0
.LELEVEN: .double 11.0
.LE99:    .double 1e-99
.LE36:    .double 1e-36
.LP85:    .double 0.85
.LP10:    .double 0.1
.LP75:    .double 0.75
.LP50:    .double 0.5
.LP60:    .double 0.6
.LP30:    .double 0.3
.LQUART:  .double 0.25
.LHALF:   .double 0.5
.LC1312:  .quad 0x3ff1555555555555        # 13.0/12.0
    .section .note.GNU-stack,"",@progbits
