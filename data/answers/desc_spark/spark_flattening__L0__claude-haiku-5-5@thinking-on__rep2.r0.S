# x86-64 implementation of spark_flattening (GNU as, AT&T syntax, System V ABI)
#   rdi = n, rsi = q, rdx = flat
#
# Register use:
#   r8   = q + 56*(i+3), base address of cell i (cell i+k is at r8 + 56*k)
#   r10  = i
#   xmm7 = m (running minimum for the current i)
#   xmm8 = 0.85, xmm9 = 0.85-0.75, xmm10 = 1e-99, xmm11 = 0.75,
#   xmm12 = 0.75-0.25, xmm13 = 1.0, xmm14 = +0.0, xmm15 = |x| bit mask
#
# The C ternaries are mapped onto MINSD/MAXSD, whose "dest > src ? dest : src"
# (resp. "dest < src ? dest : src") behaviour, including the NaN case, matches
# the C expressions exactly.

    .globl spark_flattening
    .type  spark_flattening, @function

    .section .rodata
    .align 8
.Lc_085:  .double 0.85
.Lc_075:  .double 0.75
.Lc_05:   .double 0.5
.Lc_1:    .double 1.0
.Lc_1e99: .double 1e-99

    .text

# One evaluation of the inner-loop body for neighbour cell ii = i + j.
# Arguments are byte displacements relative to r8:
#   pa = PRES(ii+1)   pb = PRES(ii-1)
#   pc = PRES(ii+2)   pd = PRES(ii-2)
#   gm = GAMC(ii)     pr = PRES(ii)
#   vxp = VELX(ii+1)  vxm = VELX(ii-1)
.macro FLAT_STEP pa, pb, pc, pd, gm, pr, vxp, vxm
    movsd   \pa(%r8), %xmm0        # PRES(ii+1)
    subsd   \pb(%r8), %xmm0        # dp = PRES(ii+1) - PRES(ii-1)
    movsd   \pc(%r8), %xmm1        # PRES(ii+2)
    subsd   \pd(%r8), %xmm1        # dp2 = PRES(ii+2) - PRES(ii-2)
    andpd   %xmm15, %xmm0          # ad  = |dp|
    andpd   %xmm15, %xmm1          # ad2 = |dp2|
    maxsd   %xmm10, %xmm1          # (ad2 > 1e-99) ? ad2 : 1e-99
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2           # beta = ad / denom
    movsd   \gm(%r8), %xmm3        # GAMC(ii)
    mulsd   \pr(%r8), %xmm3        # GAMC(ii) * PRES(ii)
    divsd   %xmm3, %xmm0           # z = ad / (GAMC*PRES)
    movapd  %xmm8, %xmm4          # 0.85
    subsd   %xmm2, %xmm4           # 0.85 - beta
    divsd   %xmm9, %xmm4           # f = (0.85 - beta) / (0.85 - 0.75)
    minsd   %xmm13, %xmm4          # f = (f < 1.0) ? f : 1.0
    maxsd   %xmm14, %xmm4          # f = (f > 0.0) ? f : 0.0
    movsd   \vxp(%r8), %xmm5       # VELX(ii+1)
    movsd   \vxm(%r8), %xmm6       # VELX(ii-1)
    ucomisd %xmm5, %xmm6           # flags for xmm6 ? xmm5 (ordered "greater" test)
    ja      .Lthen\@               # taken iff VELX(ii+1) < VELX(ii-1)
    movapd  %xmm13, %xmm4          # else: f = 1.0
    jmp     .Lmin\@
.Lthen\@:
    movapd  %xmm11, %xmm5         # 0.75
    subsd   %xmm0, %xmm5           # 0.75 - z
    divsd   %xmm12, %xmm5          # fz = (0.75 - z) / (0.75 - 0.25)
    minsd   %xmm13, %xmm5          # fz = (fz < 1.0) ? fz : 1.0
    maxsd   %xmm5, %xmm4           # f = (f > fz) ? f : fz
.Lmin\@:
    minsd   %xmm4, %xmm7           # m = (m < f) ? m : f
.endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    movsd   .Lc_085(%rip), %xmm8
    movsd   .Lc_075(%rip), %xmm11
    movsd   .Lc_05(%rip), %xmm12
    movsd   .Lc_1(%rip), %xmm13
    movsd   .Lc_1e99(%rip), %xmm10
    xorpd   %xmm14, %xmm14         # +0.0
    movapd  %xmm8, %xmm9
    subsd   %xmm11, %xmm9          # 0.85 - 0.75
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm15           # sign-clear mask for fabs

    leaq    168(%rsi), %r8         # base of cell 0 = q + 56*3
    xorl    %r10d, %r10d           # i = 0

.Lloop:
    movsd   .Lc_1(%rip), %xmm7     # m = 1.0

    # ii = i-1
    FLAT_STEP 32, -80, 88, -136, -16, -24, 8, -104
    # ii = i
    FLAT_STEP 88, -24, 144, -80, 40, 32, 64, -48
    # ii = i+1
    FLAT_STEP 144, 32, 200, -24, 96, 88, 120, 8

    movsd   %xmm7, (%rdx,%r10,8)  # flat[i] = m
    addq    $56, %r8
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lloop

.Lret:
    ret

    .size spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
