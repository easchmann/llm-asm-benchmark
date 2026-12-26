# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# rdi = n
# rsi = q
# xmm0 = tiny
# rdx = shock
#
# Cell j is located at byte offset 56*(j+1) from q (7 doubles * 8 bytes = 56).
# Field offsets within a cell (in bytes): DENS=0 VELX=8 VELY=16 VELZ=24
# PRES=32 GAMC=40 RHOE=48

    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   %xmm0, %xmm15        # keep tiny safe across the loop

    xorq    %rcx, %rcx           # i = 0

.Lloop:
    # pointer to cell (i-1): offset 56*i
    movq    %rcx, %r8
    imulq   $56, %r8, %r8
    addq    %rsi, %r8            # r8 = &Q(i-1,0)

    # pointer to cell (i): offset 56*(i+1)
    leaq    1(%rcx), %r9
    imulq   $56, %r9, %r9
    addq    %rsi, %r9            # r9 = &Q(i,0)

    # pointer to cell (i+1): offset 56*(i+2)
    leaq    2(%rcx), %r10
    imulq   $56, %r10, %r10
    addq    %rsi, %r10           # r10 = &Q(i+1,0)

    movq    $0x7FEFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm1          # minp = DBL_MAX
    movq    %rax, %xmm2          # minc = DBL_MAX

    # ---- cell i-1 ----
    movsd   32(%r8), %xmm3
    minsd   %xmm3, %xmm1
    movsd   0(%r8), %xmm4
    movsd   %xmm15, %xmm5
    maxsd   %xmm4, %xmm5         # denom = max(dens,tiny)
    movsd   40(%r8), %xmm6
    mulsd   32(%r8), %xmm6       # gamc*pres
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm2

    # ---- cell i ----
    movsd   32(%r9), %xmm3
    minsd   %xmm3, %xmm1
    movsd   0(%r9), %xmm4
    movsd   %xmm15, %xmm5
    maxsd   %xmm4, %xmm5
    movsd   40(%r9), %xmm6
    mulsd   32(%r9), %xmm6
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm2

    # ---- cell i+1 ----
    movsd   32(%r10), %xmm3
    minsd   %xmm3, %xmm1
    movsd   0(%r10), %xmm4
    movsd   %xmm15, %xmm5
    maxsd   %xmm4, %xmm5
    movsd   40(%r10), %xmm6
    mulsd   32(%r10), %xmm6
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm2

    # xmm1 = minp, xmm2 = minc

    # divv = 0.5*(VELX(i+1) - VELX(i-1))
    movsd   8(%r10), %xmm3
    movsd   8(%r8), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   .Lhalf(%rip), %xmm3   # xmm3 = divv

    # gradp = |0.5*(PRES(i+1) - PRES(i-1))|
    movsd   32(%r10), %xmm6
    movsd   32(%r8), %xmm7
    subsd   %xmm7, %xmm6
    mulsd   .Lhalf(%rip), %xmm6
    andpd   .Lmask_abs(%rip), %xmm6   # xmm6 = gradp

    # cond1: gradp >= 0.5*minp
    movsd   %xmm1, %xmm9
    mulsd   .Lhalf(%rip), %xmm9       # 0.5*minp
    xorl    %eax, %eax
    comisd  %xmm9, %xmm6              # compare gradp (dest) to 0.5*minp (src)
    setae   %al                        # CF=0 => gradp >= 0.5*minp

    # cond2: -(0.1*minc) >= divv
    pxor    %xmm11, %xmm11
    movsd   .Lpointone(%rip), %xmm10
    mulsd   %xmm2, %xmm10              # 0.1*minc
    subsd   %xmm10, %xmm11             # xmm11 = -(0.1*minc)
    xorl    %r11d, %r11d
    comisd  %xmm3, %xmm11              # compare -(0.1*minc) (dest) to divv (src)
    setae   %r11b                      # CF=0 => -(0.1*minc) >= divv

    andl    %r11d, %eax                # eax = cond1 && cond2
    movslq  %eax, %rax

    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:       .double 0.5
.Lpointone:   .double 0.1
    .align 16
.Lmask_abs:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
