# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# G = 3, 7 doubles per cell, Q(i,v) = q[7*(i+3)+v]
# enum: DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6

.text
.globl spark_flattening
.type spark_flattening,@function
spark_flattening:
    # compute a function f(ii) for a given cell index ii, inlined per loop
    # We'll implement with a helper computed inline via a small loop over ii.
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax        # i = 0

.Louter:
    movsd   .Lone(%rip), %xmm8   # m = 1.0

    leaq    -1(%rax), %rcx       # ii = i-1
    movq    $3, %r8              # counter of 3 iterations (ii, ii+1, ii+2 relative)

.Linner:
    # compute f for ii = rcx
    # addresses: Q(k,v) = q + 56*(k+3) + 8*v   (56 = 7*8)
    leaq    3(%rcx), %r9         # k+3 for ii
    leaq    4(%rcx), %r10        # k+3 for ii+1
    leaq    2(%rcx), %r11        # k+3 for ii-1
    leaq    5(%rcx), %r12        # k+3 for ii+2
    leaq    1(%rcx), %r13        # k+3 for ii-2

    # byte offsets = idx*56
    imulq   $56, %r9, %r9
    imulq   $56, %r10, %r10
    imulq   $56, %r11, %r11
    imulq   $56, %r12, %r12
    imulq   $56, %r13, %r13

    addq    %rsi, %r9
    addq    %rsi, %r10
    addq    %rsi, %r11
    addq    %rsi, %r12
    addq    %rsi, %r13

    # dp = Q(ii+1,PRES) - Q(ii-1,PRES)   PRES offset = 4*8=32
    movsd   32(%r10), %xmm0
    subsd   32(%r11), %xmm0        # xmm0 = dp

    # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
    movsd   32(%r12), %xmm1
    subsd   32(%r13), %xmm1        # xmm1 = dp2

    movapd  %xmm0, %xmm2
    andpd   .Labsmask(%rip), %xmm2  # ad = |dp|
    movapd  %xmm1, %xmm3
    andpd   .Labsmask(%rip), %xmm3  # ad2 = |dp2|

    movsd   .Ltiny(%rip), %xmm4
    maxsd   %xmm3, %xmm4            # xmm4 = max(ad2, tiny)... wait order
    # maxsd dst,src computes dst = max(dst,src); we want ad2>1e-99?ad2:1e-99
    # that's max(ad2, 1e-99) only if ad2 is NaN-free; fine since all positive-ish
    # recompute properly: xmm4 currently = max(tiny, ad2) same as max(ad2,tiny)
    movapd  %xmm4, %xmm5            # xmm5 = denom

    movapd  %xmm2, %xmm6
    divsd   %xmm5, %xmm6            # beta = ad/denom

    # z = ad / (Q(ii,GAMC)*Q(ii,PRES))   GAMC offset=5*8=40, PRES offset=32
    movsd   40(%r9), %xmm7
    mulsd   32(%r9), %xmm7           # xmm7 = gamc*pres
    movapd  %xmm2, %xmm9
    divsd   %xmm7, %xmm9             # z

    # f = (0.85 - beta)/(0.10)
    movsd   .Lc085(%rip), %xmm10
    subsd   %xmm6, %xmm10
    mulsd   .Linv010(%rip), %xmm10   # f

    minsd   .Lone(%rip), %xmm10
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10           # f clamped [0,1]

    # compare VELX(ii+1) < VELX(ii-1)   VELX offset = 1*8=8
    movsd   8(%r10), %xmm12
    movsd   8(%r11), %xmm13
    comisd  %xmm13, %xmm12            # compare velx(ii+1) vs velx(ii-1)
    jae     .Lelse_branch

    # fz = (0.75 - z)/0.5
    movsd   .Lc075(%rip), %xmm14
    subsd   %xmm9, %xmm14
    mulsd   .Linv05(%rip), %xmm14     # fz
    minsd   .Lone(%rip), %xmm14
    xorpd   %xmm15, %xmm15
    maxsd   %xmm15, %xmm14             # fz clamped to >=0 (no upper clamp beyond min1 done)

    maxsd   %xmm14, %xmm10              # f = max(f, fz)
    jmp     .Lafter_branch

.Lelse_branch:
    movsd   .Lone(%rip), %xmm10         # f = 1.0

.Lafter_branch:
    minsd   %xmm10, %xmm8                # m = min(m, f)

    incq    %rcx
    decq    %r8
    jnz     .Linner

    movsd   %xmm8, (%rdx, %rax, 8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Louter

.Ldone:
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Ltiny:
    .double 1e-99
.Lone:
    .double 1.0
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Linv010:
    .double 10.0
.Linv05:
    .double 2.0

.size spark_flattening, .-spark_flattening
