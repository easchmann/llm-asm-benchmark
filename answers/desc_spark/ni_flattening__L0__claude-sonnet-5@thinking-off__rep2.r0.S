# void ni_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# struct cell: 7 doubles: DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6
# Q(i,v) = q[7*(i+2)+v]

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx            # i = 0

    movsd   .Lc_1e99(%rip), %xmm8
    movsd   .Lc_085(%rip), %xmm9
    movsd   .Lc_010(%rip), %xmm10
    movsd   .Lc_1(%rip), %xmm11
    movsd   .Lc_0(%rip), %xmm12
    movsd   .Lc_075(%rip), %xmm13
    movsd   .Lc_050(%rip), %xmm14

.Lloop:
    # base index for cell i : idx = (i+2)*7
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $7, %rax, %rax        # rax = 7*(i+2)  -> offset units of double (index)
    leaq    (%rsi,%rax,8), %r8    # r8 = &Q(i,0)

    # Q(i+1,PRES) at r8 + 7*8 + 4*8 = r8 + 88
    movsd   88(%r8), %xmm0
    # Q(i-1,PRES) at r8 - 7*8 + 4*8 = r8 - 24
    movsd   -24(%r8), %xmm1
    subsd   %xmm1, %xmm0           # dp = Q(i+1,PRES) - Q(i-1,PRES)

    # Q(i+2,PRES) at r8 + 14*8 + 4*8 = r8 + 144
    movsd   144(%r8), %xmm2
    # Q(i-2,PRES) at r8 - 14*8 + 4*8 = r8 - 80
    movsd   -80(%r8), %xmm3
    subsd   %xmm3, %xmm2            # dp2

    # abs
    andpd   .Lmask_abs(%rip), %xmm0   # dp
    andpd   .Lmask_abs(%rip), %xmm2   # dp2

    # dp2 = dp2 > 1e-99 ? dp2 : 1e-99
    movapd  %xmm2, %xmm4
    maxsd   %xmm8, %xmm4              # max(dp2,1e-99) -- since both nonneg, works as "dp2>1e-99?dp2:1e-99"
    # b = dp/dp2clamped
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5              # xmm5 = b

    # z = dp / (Q(i,GAMC)*Q(i,PRES))
    movsd   40(%r8), %xmm6            # Q(i,GAMC)  offset = 5*8=40
    movsd   32(%r8), %xmm7            # Q(i,PRES)  offset = 4*8=32
    mulsd   %xmm7, %xmm6              # gamma*pres
    movapd  %xmm0, %xmm3
    divsd   %xmm6, %xmm3              # xmm3 = z

    # a = (0.85 - b)/0.10
    movapd  %xmm9, %xmm4
    subsd   %xmm5, %xmm4              # 0.85 - b
    divsd   %xmm10, %xmm4             # /0.10
    minsd   %xmm11, %xmm4             # a<1?a:1
    maxsd   %xmm12, %xmm4             # a>0?a:0
    # xmm4 = a

    # f default = 1.0
    movapd  %xmm11, %xmm5             # xmm5 = f

    # check Q(i+1,VELX) < Q(i,VELX)
    movsd   8(%r8), %xmm6             # Q(i,VELX) offset = 1*8=8
    # Q(i+1,VELX): offset = 7*8+1*8 = 64
    movsd   64(%r8), %xmm7
    comisd  %xmm6, %xmm7              # compare Q(i+1,VELX) vs Q(i,VELX)
    jae     .Lskip_f

    # fz = (0.75 - z)/0.50
    movapd  %xmm13, %xmm0
    subsd   %xmm3, %xmm0
    divsd   %xmm14, %xmm0
    minsd   %xmm11, %xmm0             # fz<1?fz:1
    # f = a > fz ? a : fz  => max(a, fz)
    movapd  %xmm4, %xmm5
    maxsd   %xmm0, %xmm5

.Lskip_f:
    minsd   %xmm11, %xmm5             # f<1?f:1

    movsd   %xmm5, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Lmask_abs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Lc_1e99:
    .double 1e-99
.Lc_085:
    .double 0.85
.Lc_010:
    .double 0.10
.Lc_1:
    .double 1.0
.Lc_0:
    .double 0.0
.Lc_075:
    .double 0.75
.Lc_050:
    .double 0.50
