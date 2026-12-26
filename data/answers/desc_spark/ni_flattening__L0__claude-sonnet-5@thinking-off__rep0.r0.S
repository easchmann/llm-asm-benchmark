# void ni_flattening(long n, const double *q, double *flat)
# q: cell i, value v => q[7*(i+2)+v]
# enum { DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 }
#
# rdi = n, rsi = q, rdx = flat

.text
.globl ni_flattening
.type ni_flattening,@function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx        # i = 0

    movsd   .Lc1e_99(%rip), %xmm8     # 1e-99
    movsd   .Lc0_85(%rip), %xmm9      # 0.85
    movsd   .Lc0_10(%rip), %xmm10     # 0.10
    movsd   .Lc1_0(%rip), %xmm11      # 1.0
    movsd   .Lc0_0(%rip), %xmm12      # 0.0
    movsd   .Lc0_75(%rip), %xmm13     # 0.75
    movsd   .Lc0_50(%rip), %xmm14     # 0.50

.Lloop:
    # addr of cell i = rsi + 7*(i+2)*8
    movq    %rcx, %rax
    addq    $2, %rax
    leaq    (%rax,%rax,2), %rax    # rax*3 ... wait need *7
    # recompute properly below

    # compute base offset in bytes for cell index k: (k+2)*7*8 = (k+2)*56
    movq    %rcx, %r8
    addq    $2, %r8
    imulq   $56, %r8, %r8
    leaq    (%rsi,%r8), %r9        # pointer to cell i

    movq    %rcx, %r8
    addq    $3, %r8                # (i+1)+2
    imulq   $56, %r8, %r8
    leaq    (%rsi,%r8), %r10       # pointer to cell i+1

    movq    %rcx, %r8
    addq    $1, %r8                # (i-1)+2
    imulq   $56, %r8, %r8
    leaq    (%rsi,%r8), %r11       # pointer to cell i-1

    movq    %rcx, %r8
    addq    $4, %r8                # (i+2)+2
    imulq   $56, %r8, %r8
    leaq    (%rsi,%r8), %r12       # pointer to cell i+2

    movq    %rcx, %r8
    # (i-2)+2 = i
    imulq   $56, %r8, %r8
    leaq    (%rsi,%r8), %r13       # pointer to cell i-2

    # dp = Q(i+1,PRES) - Q(i-1,PRES)
    movsd   32(%r10), %xmm0       # PRES = index 4 -> offset 32
    movsd   32(%r11), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0   # dp = fabs(dp)

    # dp2 = Q(i+2,PRES) - Q(i-2,PRES)
    movsd   32(%r12), %xmm1
    movsd   32(%r13), %xmm2
    subsd   %xmm2, %xmm1
    andpd   .Labsmask(%rip), %xmm1   # dp2 = fabs(dp2)

    # b = dp / max(dp2, 1e-99)
    maxsd   %xmm8, %xmm1
    movapd  %xmm0, %xmm3
    divsd   %xmm1, %xmm3          # xmm3 = b

    # z = dp / (Q(i,GAMC) * Q(i,PRES))
    movsd   40(%r9), %xmm4        # GAMC = index 5 -> offset 40
    movsd   32(%r9), %xmm5        # PRES of cell i
    mulsd   %xmm5, %xmm4          # gamc*pres
    movapd  %xmm0, %xmm6
    divsd   %xmm4, %xmm6          # xmm6 = z

    # a = (0.85 - b)/0.10
    movapd  %xmm9, %xmm7
    subsd   %xmm3, %xmm7
    divsd   %xmm10, %xmm7         # xmm7 = a
    minsd   %xmm11, %xmm7
    maxsd   %xmm12, %xmm7         # a clamped [0,1]

    # f = 1.0 default
    movapd  %xmm11, %xmm0         # xmm0 = f

    # compare Q(i+1,VELX) < Q(i,VELX)
    movsd   8(%r10), %xmm1        # VELX index1 offset 8, cell i+1
    movsd   8(%r9), %xmm2         # VELX cell i
    comisd  %xmm2, %xmm1          # compare xmm1 (i+1) vs xmm2 (i)
    jae     .Lskip_f

    # fz = (0.75 - z)/0.50
    movapd  %xmm13, %xmm3
    subsd   %xmm6, %xmm3
    divsd   %xmm14, %xmm3         # xmm3 = fz
    minsd   %xmm11, %xmm3         # fz = min(fz,1.0)

    # f = max(a, fz)
    movapd  %xmm7, %xmm0
    maxsd   %xmm3, %xmm0

.Lskip_f:
    minsd   %xmm11, %xmm0         # f = min(f,1.0)

    movsd   %xmm0, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.size ni_flattening, .-ni_flattening

.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.align 8
.Lc1e_99:
    .double 1e-99
.Lc0_85:
    .double 0.85
.Lc0_10:
    .double 0.10
.Lc1_0:
    .double 1.0
.Lc0_0:
    .double 0.0
.Lc0_75:
    .double 0.75
.Lc0_50:
    .double 0.50
