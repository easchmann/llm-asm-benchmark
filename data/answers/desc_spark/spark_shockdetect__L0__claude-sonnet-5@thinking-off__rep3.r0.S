# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# rdi = n
# rsi = q
# xmm0 = tiny
# rdx = shock
#
# Memory layout: q holds 7 doubles per cell, cells indexed -1..n, index i -> q+7*(i+1)
# DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6

.text
.globl spark_shockdetect
.type spark_shockdetect,@function

spark_shockdetect:
    # save args
    testq   %rdi, %rdi
    jle     .Ldone

    # we'll use:
    # r8 = n
    # r9 = q
    # r10 = shock
    # xmm15 = tiny
    movq    %rdi, %r8
    movq    %rsi, %r9
    movq    %rdx, %r10
    movsd   %xmm0, %xmm15

    xorq    %rcx, %rcx          # i = 0

.Lloop:
    # compute for ii = i-1, i, i+1: pres and sound speed, track min
    # offset of cell ii's base = 7*(ii+1)*8 = 56*(ii+1) bytes from q
    # i-1 -> cell index i-1, base = 56*i
    # i   -> base = 56*(i+1)
    # i+1 -> base = 56*(i+2)

    movq    %rcx, %rax
    imulq   $56, %rax, %rax     # rax = 56*i  -> base for ii=i-1
    leaq    (%r9,%rax), %r11    # r11 = pointer to cell (i-1)'s data

    # load minp, minc init with DBL_MAX
    movabsq $0x7FEFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm1         # minp
    movq    %rax, %xmm2         # minc

    # process 3 cells: r11, r11+56, r11+112
    xorq    %rax, %rax          # loop counter for ii offset: 0,1,2
.Linner:
    # ptr = r11 + rax*56
    movq    %rax, %rdx
    imulq   $56, %rdx, %rdx
    leaq    (%r11,%rdx), %rsi

    movsd   32(%rsi), %xmm3     # PRES
    movsd   0(%rsi), %xmm4      # DENS
    movsd   40(%rsi), %xmm5     # GAMC

    # r = DENS, denom = (r > tiny ? r : tiny)
    movsd   %xmm4, %xmm6
    movsd   %xmm15, %xmm7
    comisd  %xmm7, %xmm6        # compare DENS vs tiny
    maxsd   %xmm7, %xmm6        # xmm6 = max(DENS, tiny)  -- works since both positive-ish
    # Note: maxsd gives max(dest,src) with proper NaN handling not needed here.
    # c = sqrt(GAMC * PRES / denom)
    mulsd   %xmm3, %xmm5        # xmm5 = GAMC*PRES
    divsd   %xmm6, %xmm5        # xmm5 = GAMC*PRES/denom
    sqrtsd  %xmm5, %xmm5        # xmm5 = c

    minsd   %xmm3, %xmm1        # minp = min(minp, p)
    minsd   %xmm5, %xmm2        # minc = min(minc, c)

    incq    %rax
    cmpq    $3, %rax
    jl      .Linner

    # now compute divv and gradp using cell i-1 and i+1
    # cell i-1 base = r11, cell i+1 base = r11+112
    movsd   8(%r11), %xmm3      # VELX of i-1
    movsd   8+112(%r11), %xmm4  # VELX of i+1
    subsd   %xmm3, %xmm4        # xmm4 = VELX(i+1) - VELX(i-1)
    mulsd   .Lhalf(%rip), %xmm4 # divv

    movsd   32(%r11), %xmm5     # PRES of i-1
    movsd   32+112(%r11), %xmm6 # PRES of i+1
    subsd   %xmm5, %xmm6        # gradp_raw = PRES(i+1)-PRES(i-1)
    mulsd   .Lhalf(%rip), %xmm6 # gradp = 0.5*(...)
    # abs value
    andpd   .Labsmask(%rip), %xmm6

    # minp*0.5
    movsd   %xmm1, %xmm7
    mulsd   .Lhalf(%rip), %xmm7

    # cond1: gradp >= 0.5*minp
    xorq    %rax, %rax
    comisd  %xmm7, %xmm6
    jb      .Lsetshock0          # if gradp < 0.5*minp, shock=0
    # cond2: -(0.1*minc) >= divv  <=>  divv <= -(0.1*minc)
    movsd   %xmm2, %xmm8
    mulsd   .Ltenth(%rip), %xmm8
    xorpd   .Lsignmask(%rip), %xmm8   # negate: -(0.1*minc)
    comisd  %xmm4, %xmm8        # compare xmm8 (=-(0.1*minc)) with divv
    jb      .Lsetshock0          # if -(0.1*minc) < divv, condition false
    movq    $1, %rax
    jmp     .Lstoreshock

.Lsetshock0:
    xorq    %rax, %rax

.Lstoreshock:
    movq    %rax, (%r10,%rcx,8)

    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.align 16
.Lhalf:
    .quad 0x3FE0000000000000   # 0.5
    .quad 0
.Ltenth:
    .quad 0x3FB999999999999A   # 0.1
    .quad 0
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
