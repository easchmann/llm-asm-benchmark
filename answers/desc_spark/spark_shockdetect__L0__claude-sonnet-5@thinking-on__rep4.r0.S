# spark_shockdetect: shock detection kernel
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# ABI (SysV x86-64):
#   rdi = n
#   rsi = q
#   xmm0 = tiny
#   rdx = shock
#
# Layout: Q(i,v) = q[7*(i+1)+v], double offsets (bytes):
#   DENS=0, VELX=8, VELY=16, VELZ=24, PRES=32, GAMC=40, RHOE=48

    .section .rodata
    .align 8
.Lconst_half:
    .quad 0x3FE0000000000000      # 0.5
.Lconst_tenth:
    .quad 0x3FB999999999999A      # 0.1
.Lconst_absmask:
    .quad 0x7FFFFFFFFFFFFFFF      # abs mask for double

    .section .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function
spark_shockdetect:
    movapd  %xmm0, %xmm15          # xmm15 = tiny (kept for whole function)
    leaq    56(%rsi), %r8          # r8 = pointer to cell 0 base (Q(0,DENS))
    movq    %rdx, %r9              # r9 = shock output pointer (current)
    movq    %rdi, %r10             # r10 = n (loop bound)
    xorq    %rcx, %rcx             # rcx = i = 0

    movsd   .Lconst_half(%rip), %xmm11
    movsd   .Lconst_tenth(%rip), %xmm12
    movsd   .Lconst_absmask(%rip), %xmm10
    xorpd   %xmm14, %xmm14         # xmm14 = 0.0 (used for negation)

.Lloop:
    cmpq    %r10, %rcx
    jge     .Ldone

    # ---------------- ii = i - 1 ----------------
    leaq    -56(%r8), %r11
    movsd   (%r11), %xmm3           # r
    movsd   40(%r11), %xmm4         # gamc
    movsd   32(%r11), %xmm6         # p0  (kept for gradp)
    movsd   8(%r11), %xmm8          # v0  (kept for divv)
    maxsd   %xmm15, %xmm3           # r = max(r, tiny)
    mulsd   %xmm6, %xmm4            # gamc*p0
    divsd   %xmm3, %xmm4            # gamc*p0/r
    sqrtsd  %xmm4, %xmm0            # c0
    movapd  %xmm6, %xmm1            # minp = p0
    movapd  %xmm0, %xmm2            # minc = c0

    # ---------------- ii = i ----------------
    movq    %r8, %r11
    movsd   (%r11), %xmm3
    movsd   40(%r11), %xmm4
    movsd   32(%r11), %xmm5         # p (not kept)
    maxsd   %xmm15, %xmm3
    mulsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    sqrtsd  %xmm4, %xmm0            # c
    minsd   %xmm5, %xmm1            # minp = min(minp, p)
    minsd   %xmm0, %xmm2            # minc = min(minc, c)

    # ---------------- ii = i + 1 ----------------
    leaq    56(%r8), %r11
    movsd   (%r11), %xmm3
    movsd   40(%r11), %xmm4
    movsd   32(%r11), %xmm7         # p2 (kept for gradp)
    movsd   8(%r11), %xmm9          # v2 (kept for divv)
    maxsd   %xmm15, %xmm3
    mulsd   %xmm7, %xmm4
    divsd   %xmm3, %xmm4
    sqrtsd  %xmm4, %xmm0            # c2
    minsd   %xmm7, %xmm1            # minp final
    minsd   %xmm0, %xmm2            # minc final

    # divv = 0.5*(v2 - v0)
    subsd   %xmm8, %xmm9
    mulsd   %xmm11, %xmm9

    # gradp = |0.5*(p2 - p0)|
    subsd   %xmm6, %xmm7
    mulsd   %xmm11, %xmm7
    andpd   %xmm10, %xmm7

    # threshold = 0.5*minp
    mulsd   %xmm11, %xmm1

    # cond1: gradp >= threshold
    ucomisd %xmm1, %xmm7
    setae   %al

    # t2 = 0.1*minc ; negt2 = -t2
    mulsd   %xmm12, %xmm2
    movapd  %xmm14, %xmm5
    subsd   %xmm2, %xmm5

    # cond2: negt2 >= divv
    ucomisd %xmm9, %xmm5
    setae   %dl

    andb    %dl, %al
    movzbq  %al, %rax
    movq    %rax, (%r9)

    addq    $56, %r8
    addq    $8, %r9
    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret
    .size spark_shockdetect, . - spark_shockdetect
