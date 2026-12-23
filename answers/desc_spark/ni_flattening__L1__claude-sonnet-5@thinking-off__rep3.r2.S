# void ni_flattening(long n, const double *q, double *flat)
# q layout: 7 doubles per cell, cell index offset by +2, cells -2..n+1
#   element 0 = density, 1 = u, 2 = v, 3 = w, 4 = pressure, 5 = gamma, 6 = internal energy
#
# for i = 0 to n-1:
#   d1 = abs of p at i+1 minus p at i-1
#   d2 = abs of p at i+2 minus p at i-2
#   b  = d1 divided by max of d2 and 1e-99
#   z  = d1 divided by gamma at i times p at i
#   a  = clamp01 of 0.85 minus b all divided by 0.10
#   f  = 1
#   if u at i+1 is less than u at i, then f = max of a and clamp01 of 0.75 minus z all divided by 0.50
#   flat at i = min of 1 and f

.text
.globl ni_flattening
.type ni_flattening,@function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lone(%rip), %xmm8
    movsd   .Lzero(%rip), %xmm9
    movsd   .Leps(%rip), %xmm10
    movsd   .Linvb(%rip), %xmm11
    movsd   .Linvz(%rip), %xmm12
    movsd   .L085(%rip), %xmm13
    movsd   .L075(%rip), %xmm14

    xorq    %rcx, %rcx

.Lloop:
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    addq    %rsi, %rax

    movsd   32(%rax), %xmm1
    movsd   -24(%rax), %xmm2
    movsd   88(%rax), %xmm3
    movsd   -80(%rax), %xmm4
    movsd   144(%rax), %xmm5

    movsd   %xmm3, %xmm6
    subsd   %xmm2, %xmm6
    andpd   .Labsmask(%rip), %xmm6

    movsd   %xmm5, %xmm7
    subsd   %xmm4, %xmm7
    andpd   .Labsmask(%rip), %xmm7

    maxsd   %xmm10, %xmm7

    movsd   %xmm6, %xmm0
    divsd   %xmm7, %xmm0

    movsd   40(%rax), %xmm15
    mulsd   %xmm1, %xmm15

    movsd   %xmm6, %xmm1
    divsd   %xmm15, %xmm1

    movsd   %xmm13, %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm11, %xmm2
    maxsd   %xmm9, %xmm2
    minsd   %xmm8, %xmm2

    movsd   %xmm8, %xmm3

    movsd   96(%rax), %xmm4
    movsd   8(%rax), %xmm5
    comisd  %xmm5, %xmm4
    jae     .Lstore

    movsd   %xmm14, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   %xmm12, %xmm6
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
