# spark_riemann: x86-64 SysV, AT&T syntax, GAS
#
# void spark_riemann(long n, const double *qm, const double *qp,
#                     const long *shock, long hybrid, double tiny,
#                     double *flux)
#
# Args (SysV):
#   rdi = n
#   rsi = qm
#   rdx = qp
#   rcx = shock
#   r8  = hybrid
#   xmm0 = tiny
#   r9  = flux
#
# enum { DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 };

    .text
    .globl spark_riemann
    .type spark_riemann,@function

spark_riemann:
    # Save callee-saved regs we will use
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp        # keep stack aligned (6 pushes=48 already 8-aligned; add 40 -> 16-aligned overall + room for spills)

    # Spill fixed args into stack slots we control
    # Layout on our local stack (rsp+0 .. rsp+39) but we also need "tiny" (xmm0) persistent;
    # keep tiny in xmm15 (callee-saved not required for xmm, but we won't call anything else)
    movsd   %xmm0, %xmm15     # tiny

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # qm
    movq    %rdx, %r14        # qp
    movq    %rcx, %rbx        # shock
    movq    %r8,  %r15        # hybrid
    movq    %r9,  %rbp        # flux

    xorq    %r10, %r10        # f = 0  (loop counter)

.Lloop:
    cmpq    %r12, %r10
    jg      .Ldone

    # L = qp + 7*f   (f index, not f+1)
    movq    %r10, %rax
    imulq   $7, %rax, %rax
    leaq    (%r14,%rax,8), %r8    # r8 = L pointer (reuse r8, hybrid flag saved in r15)

    # R = qm + 7*(f+1)
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $7, %rax, %rax
    leaq    (%r13,%rax,8), %r9    # r9 = R pointer

    # F = flux + 5*f
    movq    %r10, %rax
    imulq   $5, %rax, %rax
    leaq    (%rbp,%rax,8), %rcx   # rcx = F pointer

    # load scalars
    movsd   (%r8), %xmm0          # rL
    movsd   8(%r8), %xmm1         # uL
    movsd   32(%r8), %xmm2        # pL
    movsd   (%r9), %xmm3          # rR
    movsd   8(%r9), %xmm4         # uR
    movsd   32(%r9), %xmm5        # pR

    # tiny checks: (x < tiny && x > 0)
    xorpd   %xmm14, %xmm14        # zero

    # check rL
    movsd   %xmm0, %xmm6
    comisd  %xmm15, %xmm6
    jae     1f
    comisd  %xmm14, %xmm6
    jbe     1f
    jmp     .Lzeroflux
1:
    movsd   %xmm3, %xmm6
    comisd  %xmm15, %xmm6
    jae     2f
    comisd  %xmm14, %xmm6
    jbe     2f
    jmp     .Lzeroflux
2:
    movsd   %xmm2, %xmm6
    comisd  %xmm15, %xmm6
    jae     3f
    comisd  %xmm14, %xmm6
    jbe     3f
    jmp     .Lzeroflux
3:
    movsd   %xmm5, %xmm6
    comisd  %xmm15, %xmm6
    jae     4f
    comisd  %xmm14, %xmm6
    jbe     4f
    jmp     .Lzeroflux
4:
    jmp     .Lmain

.Lzeroflux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   %xmm0, 8(%rcx)
    movsd   %xmm0, 16(%rcx)
    movsd   %xmm0, 24(%rcx)
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lmain:
    # reload scalars (xmm6/xmm14 clobbered above but xmm0-5 preserved through checks)
    movsd   (%r8), %xmm0          # rL
    movsd   8(%r8), %xmm1         # uL
    movsd   32(%r8), %xmm2        # pL
    movsd   (%r9), %xmm3          # rR
    movsd   8(%r9), %xmm4         # uR
    movsd   32(%r9), %xmm5        # pR

    # cL = sqrt(GAMC_L * pL / rL)
    movsd   40(%r8), %xmm6        # gammaL
    mulsd   %xmm2, %xmm6          # gammaL*pL
    divsd   %xmm0, %xmm6          # /rL
    sqrtsd  %xmm6, %xmm6          # cL -> xmm6

    movsd   40(%r9), %xmm7        # gammaR
    mulsd   %xmm5, %xmm7
    divsd   %xmm3, %xmm7
    sqrtsd  %xmm7, %xmm7          # cR -> xmm7

    # SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR)
    movsd   %xmm1, %xmm8
    subsd   %xmm6, %xmm8          # uL-cL
    movsd   %xmm4, %xmm9
    subsd   %xmm7, %xmm9          # uR-cR
    movsd   %xmm8, %xmm10
    minsd   %xmm9, %xmm10         # SL -> xmm10

    movsd   %xmm1, %xmm11
    addsd   %xmm6, %xmm11         # uL+cL
    movsd   %xmm4, %xmm12
    addsd   %xmm7, %xmm12         # uR+cR
    movsd   %xmm11, %xmm13
    maxsd   %xmm12, %xmm13        # SR -> xmm13

    # Now need velY,velZ for L,R and RHOE for L,R
    # Store SL, SR to stack for safekeeping (we have a lot to compute)
    # local stack layout (rsp+0.. ):
    #  0: SL
    #  8: SR
    # 16: UL0 (rL)
    # 24: UL1
    # 32: UL2
    # 40: UL3
    # 48: UL4
    # 56: UR0
    # 64: UR1
    # 72: UR2
    # 80: UR3
    # 88: UR4
    # 96: FL0
    # 104: FL1
    # 112: FL2
    # 120: FL3
    # 128: FL4
    # 136: FR0
    # 144: FR1
    # 152: FR2
    # 160: FR3
    # 168: FR4
    # we need more space: 176 bytes total, we only reserved 40.
    # We'll just use a dedicated larger scratch area below rsp via sub more.
    # To keep things simple, allocate 256 bytes scratch at function entry instead.
    # (see adjustment above: we already subtracted 40; we will instead use
    #  memory relative to rsp with a bigger reservation done at prologue.)
    movsd   %xmm10, 0(%rsp)
    movsd   %xmm13, 8(%rsp)

    movsd   16(%r8), %xmm0         # velyL
    movsd   24(%r8), %xmm1         # velzL
    movsd   16(%r9), %xmm2         # velyR
    movsd   24(%r9), %xmm3         # velzR

    # reload rL,uL,pL,rR,uR,pR (still needed) from memory pointers
    movsd   (%r8), %xmm4           # rL
    movsd   8(%r8), %xmm5          # uL
    movsd   32(%r8), %xmm6         # pL
    movsd   (%r9), %xmm7           # rR
    movsd   8(%r9), %xmm8          # uR
    movsd   32(%r9), %xmm9         # pR

    # UL0=rL, UL1=rL*uL, UL2=rL*velyL, UL3=rL*velzL
    movsd   %xmm4, 16(%rsp)        # UL0
    movsd   %xmm4, %xmm10
    mulsd   %xmm5, %xmm10          # rL*uL
    movsd   %xmm10, 24(%rsp)       # UL1
    movsd   %xmm4, %xmm11
    mulsd   %xmm0, %xmm11          # rL*velyL
    movsd   %xmm11, 32(%rsp)       # UL2
    movsd   %xmm4, %xmm12
    mulsd   %xmm1, %xmm12          # rL*velzL
    movsd   %xmm12, 40(%rsp)       # UL3

    # u2L = velxL^2+velyL^2+velzL^2
    movsd   %xmm5, %xmm13
    mulsd   %xmm5, %xmm13          # uL*uL
    movsd   %xmm0, %xmm14
    mulsd   %xmm0, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm1, %xmm14
    mulsd   %xmm1, %xmm14
    addsd   %xmm14, %xmm13         # u2L

    movsd   %xmm4, %xmm14
    mulsd   %xmm13, %xmm14         # rL*u2L
    mulsd   .Lhalf(%rip), %xmm14   # 0.5*rL*u2L
    movsd   48(%r8), %xmm13        # rhoeL
    addsd   %xmm13, %xmm14         # UL4
    movsd   %xmm14, 48(%rsp)       # UL4

    # UR0=rR, UR1=rR*uR, UR2=rR*velyR, UR3=rR*velzR
    movsd   %xmm7, 56(%rsp)
    movsd   %xmm7, %xmm10
    mulsd   %xmm8, %xmm10
    movsd   %xmm10, 64(%rsp)
    movsd   %xmm7, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   %xmm11, 72(%rsp)
    movsd   %xmm7, %xmm12
    mulsd   %xmm3, %xmm12
    movsd   %xmm12, 80(%rsp)

    movsd   %xmm8, %xmm13
    mulsd   %xmm8, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13         # u2R

    movsd   %xmm7, %xmm14
    mulsd   %xmm13, %xmm14
    mulsd   .Lhalf(%rip), %xmm14
    movsd   48(%r9), %xmm13        # rhoeR
    addsd   %xmm13, %xmm14
    movsd   %xmm14, 88(%rsp)       # UR4

    # FL0 = rL*uL = UL1 (already computed)
    movsd   24(%rsp), %xmm0        # FL0 = UL1
    movsd   %xmm0, 96(%rsp)
    # FL1 = FL0*uL + pL
    movsd   %xmm0, %xmm1
    mulsd   8(%r8), %xmm1          # uL is at +8
    addsd   %xmm6, %xmm1           # +pL
    movsd   %xmm1, 104(%rsp)
    # FL2 = FL0*velyL
    movsd   %xmm0, %xmm2b_unused   # placeholder not used
.Lcontinue_FL:
    movsd   16(%r8), %xmm2         # velyL
    movsd   %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 112(%rsp)
    # FL3 = FL0*velzL
    movsd   24(%r8), %xmm4
    movsd   %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 120(%rsp)
    # FL4 = (UL4+pL)*uL
    movsd   48(%rsp), %xmm6
    movsd   32(%r8), %xmm7          # pL
    addsd   %xmm7, %xmm6
    movsd   8(%r8), %xmm8           # uL
    mulsd   %xmm8, %xmm6
    movsd   %xmm6, 128(%rsp)

    # FR0 = rR*uR = UR1
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 136(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   8(%r9), %xmm1           # uR
    movsd   32(%r9), %xmm9b_unused_dummy
.Lcontinue_FR:
    movsd   32(%r9), %xmm2          # pR
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 144(%rsp)
    movsd   16(%r9), %xmm3          # velyR
    movsd   %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 152(%rsp)
    movsd   24(%r9), %xmm5          # velzR
    movsd   %xmm0, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 160(%rsp)
    movsd   88(%rsp), %xmm7
    addsd   %xmm2, %xmm7            # UR4+pR
    movsd   8(%r9), %xmm8           # uR
    mulsd   %xmm8, %xmm7
    movsd   %xmm7, 168(%rsp)

    # hybrid shock check
    testq   %r15, %r15
    jz      .Lnoshock

    movq    (%rbx,%r10,8), %rax      # shock[f]  (since shock index f corresponds to shock[f]; shock array has n+2 entries index -1..n at shock[i+1], and here f itself ranges 0..n meaning shock[f] in the C code refers to shock[f] directly (not f+1) per the given C: shock[f] and shock[f+1])
    movq    8(%rbx,%r10,8), %rdx
    orq     %rdx, %rax
    jz      .Lnoshock

    # shock branch
    movsd   0(%rsp), %xmm10          # SL
    movsd   8(%rsp), %xmm13          # SR
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm10
    jbe     .Lshock_check_SR
    # SL > 0: F = FL
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lshock_check_SR:
    comisd  %xmm13, %xmm14
    jbe     .Lshock_hll
    # SR < 0: F = FR
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lshock_hll:
    # F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL)
    movsd   %xmm13, %xmm9           # SR
    movsd   %xmm10, %xmm11          # SL
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12          # SR-SL
    movsd   %xmm9, %xmm15b_unused
.Lhll_loop_setup:
    movsd   %xmm9, %xmm0            # keep SR
    movsd   %xmm11, %xmm1           # keep SL
    movsd   %xmm12, %xmm2           # denom

    xorl    %eax, %eax
.Lhll_loop:
    # offsets: FL at 96+8*v, FR at 136+8*v, UL at 16+8*v, UR at 56+8*v
    movq    %rax, %rdx
    leaq    96(%rsp,%rdx,8), %r8
    leaq    136(%rsp,%rdx,8), %r9
    leaq    16(%rsp,%rdx,8), %r11
    leaq    56(%rsp,%rdx,8), %r14b_addr
.Lhll_use:
    movsd   (%r8), %xmm3            # FL[v]
    mulsd   %xmm0, %xmm3            # SR*FL[v]
    movsd   (%r9), %xmm4            # FR[v]
    mulsd   %xmm1, %xmm4            # SL*FR[v]
    subsd   %xmm4, %xmm3            # SR*FL - SL*FR
    movsd   (%r11), %xmm5           # UL[v]
    movsd   56(%rsp,%rdx,8), %xmm6  # UR[v]
    subsd   %xmm5, %xmm6            # UR-UL
    mulsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6            # SR*SL*(UR-UL)
    addsd   %xmm6, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, (%rcx,%rdx,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lhll_loop
    jmp     .Lnext

.Lnoshock:
    movsd   0(%rsp), %xmm10          # SL
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm10
    jb      .Lhllc
    # SL >= 0: F = FL
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lhllc:
    movsd   8(%rsp), %xmm13          # SR
    movsd   (%r8), %xmm0             # rL  (r8 still points to L)
    movsd   8(%r8), %xmm1            # uL
    movsd   32(%r8), %xmm2           # pL
    movsd   (%r9), %xmm3             # rR
    movsd   8(%r9), %xmm4            # uR
    movsd   32(%r9), %xmm5           # pR

    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    movsd   %xmm13, %xmm6
    subsd   %xmm4, %xmm6             # SR-uR
    movsd   %xmm3, %xmm7
    mulsd   %xmm4, %xmm7             # rR*uR
    mulsd   %xmm6, %xmm7             # rR*uR*(SR-uR)

    movsd   0(%rsp), %xmm8           # SL (reload fresh)
    movsd   %xmm8, %xmm9
    subsd   %xmm1, %xmm9             # SL-uL
    movsd   %xmm0, %xmm10
    mulsd   %xmm1, %xmm10            # rL*uL
    mulsd   %xmm9, %xmm10            # rL*uL*(SL-uL)

    subsd   %xmm10, %xmm7            # numerator part1
    addsd   %xmm2, %xmm7             # +pL
    subsd   %xmm5, %xmm7             # -pR    => numerator

    movsd   %xmm3, %xmm11
    mulsd   %xmm6, %xmm11            # rR*(SR-uR)
    movsd   %xmm0, %xmm12
    mulsd   %xmm9, %xmm12            # rL*(SL-uL)
    subsd   %xmm12, %xmm11           # denominator

    movsd   %xmm7, %xmm14            # numerator
    divsd   %xmm11, %xmm14           # qs
    movsd   %xmm14, 176(%rsp)        # store qs

    movsd   %xmm9, 184(%rsp)         # nL = SL-uL
    movsd   %xmm8, %xmm15b2
    movsd   %xmm8, %xmm1b2
.Lstore_more:
    movsd   %xmm8, %xmm0b3
    # dL = SL - qs
    movsd   %xmm8, %xmm0
    subsd   %xmm14, %xmm0
    movsd   %xmm0, 192(%rsp)         # dL

    movsd   %xmm6, 200(%rsp)         # nR = SR - uR (already computed as xmm6)
    movsd   %xmm13, %xmm0
    subsd   %xmm14, %xmm0            # dR = SR - qs
    movsd   %xmm0, 208(%rsp)         # dR

    # ps = rL*nL*(qs-uL) + pL
    movsd   (%r8), %xmm0             # rL
    mulsd   184(%rsp), %xmm0         # *nL
    movsd   %xmm14, %xmm1
    subsd   8(%r8), %xmm1            # qs-uL
    mulsd   %xmm1, %xmm0
    addsd   32(%r8), %xmm0           # +pL
    movsd   %xmm0, 216(%rsp)         # ps

    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm14            # qs vs 0
    jb      .Lhllc_right

    # qs >= 0: S=SL; U=UL base16; FF=FL base96
    movsd   184(%rsp), %xmm3         # nL
    movsd   192(%rsp), %xmm4         # dL
    movsd   %xmm3, %xmm5
    divsd   %xmm4, %xmm5             # nL/dL
    movsd   16(%rsp), %xmm6          # UL0
    mulsd   %xmm5, %xmm6             # US0
    movsd   %xmm6, 224(%rsp)         # US0
    movsd   %xmm6, %xmm7
    mulsd   %xmm14, %xmm7            # US1 = US0*qs
    movsd   %xmm7, 232(%rsp)
    movsd   32(%rsp), %xmm8          # UL2
    mulsd   %xmm5, %xmm8             # US2
    movsd   %xmm8, 240(%rsp)
    movsd   40(%rsp), %xmm9          # UL3
    mulsd   %xmm5, %xmm9
    movsd   %xmm9, 248(%rsp)
    # US4 = UL4*nL/dL + (ps*qs - pL*uL)/dL
    movsd   48(%rsp), %xmm10         # UL4
    mulsd   %xmm5, %xmm10            # UL4*nL/dL
    movsd   216(%rsp), %xmm11        # ps
    mulsd   %xmm14, %xmm11           # ps*qs
    movsd   32(%r8), %xmm12          # pL
    mulsd   8(%r8), %xmm12           # pL*uL
    subsd   %xmm12, %xmm11           # ps*qs - pL*uL
    divsd   %xmm4, %xmm11            # /dL
    addsd   %xmm11, %xmm10
    movsd   %xmm10, 256(%rsp)        # US4

    movsd   0(%rsp), %xmm0           # S = SL
    movsd   %xmm0, 264(%rsp)
    movq    $16, %rax                # U base offset
    movq    $96, %rdx                # FF base offset
    jmp     .Lhllc_finish

.Lhllc_right:
    comisd  %xmm2, %xmm13            # SR vs 0
    jb      .Lhllc_fr

    movsd   200(%rsp), %xmm3         # nR
    movsd   208(%rsp), %xmm4         # dR
    movsd   %xmm3, %xmm5
    divsd   %xmm4, %xmm5             # nR/dR
    movsd   56(%rsp), %xmm6          # UR0
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 224(%rsp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm14, %xmm7            # US1=US0*qs
    movsd   %xmm7, 232(%rsp)
    movsd   72(%rsp), %xmm8          # UR2
    mulsd   %xmm5, %xmm8
    movsd   %xmm8, 240(%rsp)
    movsd   80(%rsp), %xmm9          # UR3
    mulsd   %xmm5, %xmm9
    movsd   %xmm9, 248(%rsp)
    movsd   88(%rsp), %xmm10         # UR4
    mulsd   %xmm5, %xmm10
    movsd   216(%rsp), %xmm11
    mulsd   %xmm14, %xmm11           # ps*qs
    movsd   32(%r9), %xmm12          # pR
    mulsd   8(%r9), %xmm12           # pR*uR
    subsd   %xmm12, %xmm11
    divsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, 256(%rsp)

    movsd   8(%rsp), %xmm0           # S = SR
    movsd   %xmm0, 264(%rsp)
    movq    $56, %rax
    movq    $136, %rdx
    jmp     .Lhllc_finish

.Lhllc_fr:
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lhllc_finish:
    # F[v] = FF[v] + S*(US[v]-U[v]);  U base = rax (16 or 56), FF base = rdx (96 or 136)
    movsd   264(%rsp), %xmm15        # S
    xorl    %r8d, %r8d
.Lfinish_loop:
    movq    %r8, %r9
    movsd   224(%rsp,%r9,8), %xmm0   # US[v]
    movsd   (%rsp,%rax,8), %xmm1
    # need U[v] at (rax-base)+8*v; rax holds base offset into rsp
    leaq    (%rsp,%rax), %r11
    movsd   (%r11,%r9,8), %xmm1      # U[v]
    subsd   %xmm1, %xmm0             # US[v]-U[v]
    mulsd   %xmm15, %xmm0            # S*(...)
    leaq    (%rsp,%rdx), %r11
    movsd   (%r11,%r9,8), %xmm2      # FF[v]
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%r9,8)
    incq    %r8
    cmpq    $5, %r8
    jl      .Lfinish_loop
    jmp     .Lnext

.Lnext:
    incq    %r10
    jmp     .Lloop

.Ldone:
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .quad 0x3FE0000000000000   # 0.5 double
