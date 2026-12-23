# void ni_flattening(long n, const double *q, double *flat)
# q layout: 7 doubles per cell, cell index offset by +2 (cells -2..n+1)
#   element 0 = density, 1 = u, 2 = v, 3 = w, 4 = pressure, 5 = gamma, 6 = internal energy
#
# for i = 0..n-1:
#   d1 = abs(p(i+1)-p(i-1))
#   d2 = abs(p(i+2)-p(i-2))
#   b  = d1 / max(d2, 1e-99)
#   z  = d1 / (gamma(i)*p(i))
#   a  = clamp01((0.85-b)/0.10)
#   f  = 1
#   if u(i+1) < u(i): f = max(a, clamp01((0.75-z)/0.50))
#   flat(i) = min(1, f)

.text
.globl ni_flattening
.type ni_flattening,@function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lone(%rip), %xmm8        # 1.0
    movsd   .Lzero(%rip), %xmm9       # 0.0
    movsd   .Leps(%rip), %xmm10       # 1e-99
    movsd   .Linvb(%rip), %xmm11      # 10.0
    movsd   .Linvz(%rip), %xmm12      # 2.0
    movsd   .L085(%rip), %xmm13       # 0.85
    movsd   .L075(%rip), %xmm14       # 0.75

    xorq    %rcx, %rcx                # i = 0

.Lloop:
    movq    %rcx, %rax
    addq    $2, %rax                  # rax = i+2
    imulq   $56, %rax, %rax           # byte offset of cell i
    addq    %rsi, %rax                # rax = pointer to cell i's doubles

    movsd   32(%rax), %xmm1           # p(i)   offset 4*8 = 32
    movsd   -24(%rax), %xmm2          # p(i-1) offset 32-56
    movsd   88(%rax), %xmm3           # p(i+1) offset 32+56
    movsd   -80(%rax), %xmm4          # p(i-2) offset 32-112
    movsd   144(%rax), %xmm5          # p(i+2) offset 32+112

    # d1 = |p(i+1)-p(i-1)|
    movsd   %xmm3, %xmm6
    subsd   %xmm2, %xmm6
    andpd   .Labsmask(%rip), %xmm6     # d1 in xmm6

    # d2 = |p(i+2)-p(i-2)|
    movsd   %xmm5, %xmm7
    subsd   %xmm4, %xmm7
    andpd   .Labsmask(%rip), %xmm7     # d2 in xmm7

    maxsd   %xmm10, %xmm7              # max(d2, eps)

    movsd   %xmm6, %xmm0
    divsd   %xmm7, %xmm0               # b = d1/d2

    movsd   40(%rax), %xmm15           # gamma(i) offset 5*8
    mulsd   %xmm1, %xmm15              # gamma(i)*p(i)

    movsd   %xmm6, %xmm1               # z numerator copy (d1)
    divsd   %xmm15, %xmm1               # z

    movsd   %xmm13, %xmm2
    subsd   %xmm0, %xmm2               # 0.85 - b
    mulsd   %xmm11, %xmm2               # *10
    maxsd   %xmm9, %xmm2
    minsd   %xmm8, %xmm2                # a in xmm2

    movsd   %xmm8, %xmm3                # f = 1 default

    movsd   96(%rax), %xmm4             # u(i+1) offset 1*8+56 = 64
    movsd   8(%rax), %xmm5              # u(i)   offset 1*8 = 8
    comisd  %xmm5, %xmm4
    jae     .Lstore

    movsd   %xmm14, %xmm6
    subsd   %xmm1, %xmm6                # 0.75 - z
    mulsd   %xmm12, %xmm6               # *2
    maxsd   %xmm9, %xmm6
    minsd   %xmm8, %xmm6

    maxsd   %xmm2, %xmm6
    movsd   %xmm6, %xmm3

.Lstore:
    minsd   %xmm8, %xmm3
    movsd   %xmm3, (%rdx,%rcx,8)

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
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Leps:
    .double 1e-99
.Linvb:
    .double 10.0
.Linvz:
    .double 2.0
.L085:
    .double 0.85
.L075:
    .double 0.75
