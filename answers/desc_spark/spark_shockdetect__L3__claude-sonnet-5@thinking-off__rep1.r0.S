.text
.globl spark_shockdetect
.type spark_shockdetect,@function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   %xmm0, 16(%rsp)        # spill tiny below red zone? use stack slot
    # Actually just keep tiny in xmm8 (callee-saved not needed for xmm regs across calls since no calls made)
    movsd   %xmm0, %xmm8           # xmm8 = tiny

    xorq    %rcx, %rcx             # i = 0
    movq    %rsi, %r8              # r8 = q base

.Lloop:
    # cell i-1 base offset: 7*(i-1+1)*8 = 56*i
    # cell i   base offset: 56*(i+1)
    # cell i+1 base offset: 56*(i+2)
    movq    %rcx, %rax
    imulq   $56, %rax, %r9         # r9 = offset for cell i-1 (56*i)
    leaq    56(%r9), %r10          # r10 = offset for cell i (56*(i+1))
    leaq    112(%r9), %r11         # r11 = offset for cell i+1 (56*(i+2))

    # load pressures: offset+32 (density=0,u=8,v=16,w=24,p=32,gamma=40,e=48)
    movsd   32(%r8,%r9), %xmm0     # p(i-1)
    movsd   32(%r8,%r10), %xmm1    # p(i)
    movsd   32(%r8,%r11), %xmm2    # p(i+1)

    # min pressure among the three
    movapd  %xmm0, %xmm3
    minsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3           # xmm3 = minp

    # pressure diff: |p(i+1)-p(i-1)|*0.5 >= 0.5*minp
    movapd  %xmm2, %xmm4
    subsd   %xmm0, %xmm4           # p(i+1)-p(i-1)
    movapd  %xmm4, %xmm5
    # abs
    pcmpeqd %xmm6, %xmm6
    psrlq   $1, %xmm6              # all-ones mask shifted -> sign bit mask clear top bit
    andpd   %xmm6, %xmm5           # abs(diff)
    # half*diff >= 0.5*minp  <=>  diff_abs >= minp  (multiply both sides by 2)
    comisd  %xmm3, %xmm5
    jb      .Lnoshock               # if abs(diff) < minp -> condition1 false

    # condition1 true, check condition2
    # load densities offset+0, u-velocity offset+8, gamma offset+40
    movsd   0(%r8,%r9), %xmm0      # rho(i-1)
    movsd   0(%r8,%r10), %xmm1     # rho(i)
    movsd   0(%r8,%r11), %xmm2     # rho(i+1)

    # clamp with tiny: rho = max(rho, tiny) when rho<tiny -> use maxsd? careful: need rho if rho>=tiny else tiny
    movapd  %xmm8, %xmm3
    maxsd   %xmm0, %xmm3
    movapd  %xmm3, %xmm9            # rho_eff(i-1)... wait maxsd(tiny,rho) gives max which is correct since we want tiny if rho<tiny else rho
    movapd  %xmm8, %xmm4
    maxsd   %xmm1, %xmm4
    movapd  %xmm4, %xmm10
    movapd  %xmm8, %xmm5
    maxsd   %xmm2, %xmm5
    movapd  %xmm5, %xmm11

    # reload pressures (xmm0..2 overwritten by densities, need pressures again)
    movsd   32(%r8,%r9), %xmm0     # p(i-1)
    movsd   32(%r8,%r10), %xmm1     # p(i)
    movsd   32(%r8,%r11), %xmm2     # p(i+1)

    # gamma
    movsd   40(%r8,%r9), %xmm3     # gamma(i-1)
    movsd   40(%r8,%r10), %xmm4     # gamma(i)
    movsd   40(%r8,%r11), %xmm5     # gamma(i+1)

    # cs2 = gamma*p/rho_eff
    mulsd   %xmm0, %xmm3           # gamma(i-1)*p(i-1)
    divsd   %xmm9, %xmm3           # /rho_eff(i-1)
    sqrtsd  %xmm3, %xmm3           # cs(i-1)

    mulsd   %xmm1, %xmm4
    divsd   %xmm10, %xmm4
    sqrtsd  %xmm4, %xmm4           # cs(i)

    mulsd   %xmm2, %xmm5
    divsd   %xmm11, %xmm5
    sqrtsd  %xmm5, %xmm5           # cs(i+1)

    # min cs among three
    movapd  %xmm3, %xmm6
    minsd   %xmm4, %xmm6
    minsd   %xmm5, %xmm6           # xmm6 = mincs

    # u velocities offset+8
    movsd   8(%r8,%r9), %xmm0      # u(i-1)
    movsd   8(%r8,%r11), %xmm1     # u(i+1)
    subsd   %xmm0, %xmm1           # u(i+1)-u(i-1)
    # condition2: 0.5*(u(i+1)-u(i-1)) <= -0.1*mincs
    # <=> (u(i+1)-u(i-1)) <= -0.2*mincs
    movsd   .Lconst_negpt2(%rip), %xmm2
    mulsd   %xmm6, %xmm2            # -0.2*mincs
    comisd  %xmm2, %xmm1
    ja      .Lnoshock               # if diff > threshold -> false; we need diff <= threshold

    movq    $1, %rax
    movq    %rax, (%rdx,%rcx,8)
    jmp     .Lnext

.Lnoshock:
    movq    $0, (%rdx,%rcx,8)

.Lnext:
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.align 8
.Lconst_negpt2:
    .double -0.2
