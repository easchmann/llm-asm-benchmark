# void ni_flattening(long n, const double *q, double *flat)
# q layout: 7 doubles per cell, cell index offset by +2 (cells -2..n+1)
#   [0]=density [1]=u [2]=v [3]=w [4]=pressure [5]=gamma [6]=internal energy
#
# for i = 0..n-1:
#   d1 = |p[i+1]-p[i-1]|
#   d2 = |p[i+2]-p[i-2]|
#   b  = d1 / max(d2, 1e-99)
#   z  = d1 / (gamma[i]*p[i])
#   a  = clamp01((0.85-b)/0.10)
#   f  = 1
#   if u[i+1] < u[i]: f = max(a, clamp01((0.75-z)/0.50))
#   flat[i] = min(1, f)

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
    movsd   .Linvb(%rip), %xmm11      # 1/0.10 = 10.0
    movsd   .Linvz(%rip), %xmm12      # 1/0.50 = 2.0
    movsd   .L085(%rip), %xmm13       # 0.85
    movsd   .L075(%rip), %xmm14       # 0.75

    xorq    %rcx, %rcx                # i = 0

.Lloop:
    # cell index base = i+2, stride 7 doubles = 56 bytes
    # offset for cell k (absolute index) = 56*(k+2) bytes into q
    # compute addresses for i-2, i-1, i, i+1, i+2 (all relative to cell i)
    movq    %rcx, %rax
    addq    $2, %rax                  # rax = i+2  (base index offset)
    imulq   $56, %rax, %rax           # byte offset for cell i (k=i -> +2 shift already in rax)
    # Actually rax currently = 56*(i+2) = offset for cell index i (since array stored with +2 shift)
    addq    %rsi, %rax                 # rax = pointer to cell i's doubles

    # pointer to cell i-2 : rax - 2*56
    # pointer to cell i-1 : rax - 56
    # pointer to cell i+1 : rax + 56
    # pointer to cell i+2 : rax + 112

    movsd   4*8(%rax), %xmm1           # p[i]   (pressure offset = index 4)
    movsd   4*8-56(%rax), %xmm2        # p[i-1]
    movsd   4*8+56(%rax), %xmm3        # p[i+1]
    movsd   4*8-112(%rax), %xmm4       # p[i-2]
    movsd   4*8+112(%rax), %xmm5       # p[i+2]

    # d1 = |p[i+1]-p[i-1]|
    movsd   %xmm3, %xmm6
    subsd   %xmm2, %xmm6
    andpd   .Labsmask(%rip), %xmm6     # d1 in xmm6

    # d2 = |p[i+2]-p[i-2]|
    movsd   %xmm5, %xmm7
    subsd   %xmm4, %xmm7
    andpd   .Labsmask(%rip), %xmm7     # d2 in xmm7

    # max(d2, eps)
    maxsd   %xmm10, %xmm7

    # b = d1/d2
    movsd   %xmm6, %xmm0
    divsd   %xmm7, %xmm0               # xmm0 = b

    # gamma[i] * p[i]
    movsd   5*8(%rax), %xmm15          # gamma[i]
    mulsd   %xmm1, %xmm15              # gamma[i]*p[i]

    # z = d1 / (gamma[i]*p[i])
    movsd   %xmm6, %xmm1               # reuse xmm1 for z (d1 copy)
    divsd   %xmm15, %xmm1              # xmm1 = z

    # a = clamp01((0.85-b)/0.10) = clamp01((0.85-b)*10)
    movsd   %xmm13, %xmm2
    subsd   %xmm0, %xmm2               # 0.85 - b
    mulsd   %xmm11, %xmm2              # *10
    maxsd   %xmm9, %xmm2               # max(0, .)
    minsd   %xmm8, %xmm2               # min(1, .)  -> a in xmm2

    # f = 1 default
    movsd   %xmm8, %xmm3               # f in xmm3

    # check u[i+1] < u[i]  (index 1 = x-velocity)
    movsd   1*8+56(%rax), %xmm4        # u[i+1]
    movsd   1*8(%rax), %xmm5           # u[i]
    comisd  %xmm5, %xmm4
    jae     .Lstore                    # if u[i+1] >= u[i], keep f=1

    # zf = clamp01((0.75-z)/0.50) = clamp01((0.75-z)*2)
    movsd   %xmm14, %xmm6
    subsd   %xmm1, %xmm6                # 0.75 - z
    mulsd   %xmm12, %xmm6               # *2
    maxsd   %xmm9, %xmm6
    minsd   %xmm8, %xmm6                # clamp result

    # f = max(a, zf)
    maxsd   %xmm2, %xmm6
    movsd   %xmm6, %xmm3                # f = result

.Lstore:
    minsd   %xmm8, %xmm3                # flat[i] = min(1, f)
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
