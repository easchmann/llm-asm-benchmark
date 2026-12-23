# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# Each cell is 7 doubles (56 bytes). %rax points at cell i.
# Offsets from %rax:
#   cell i-2 = -112, cell i-1 = -56, cell i+1 = +56, cell i+2 = +112
# Fields within a cell: vx = +8, pressure = +32, gamma = +40

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
        .double 1.0
.Ltiny:
        .double 1e-99
.Lc085:
        .double 0.85
.Lc010:
        .double 0.10
.Lc075:
        .double 0.75
.Lc050:
        .double 0.50

        .text
        .globl ni_flattening
        .type ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone
        leaq    112(%rsi), %rax          # pointer to cell 0
        xorq    %rcx, %rcx
        movapd  .Labsmask(%rip), %xmm8
        movsd   .Lone(%rip), %xmm9

.Lloop:
        movsd   8(%rax), %xmm0           # vx[i]
        movsd   64(%rax), %xmm1          # vx[i+1]
        ucomisd %xmm1, %xmm0             # is vx[i] > vx[i+1] ?
        jbe     .Lstore_one

        # d = |p[i+1] - p[i-1]|
        movsd   88(%rax), %xmm2
        subsd   -24(%rax), %xmm2
        andpd   %xmm8, %xmm2

        # den = max(|p[i+2] - p[i-2]|, 1e-99)
        movsd   144(%rax), %xmm3
        subsd   -80(%rax), %xmm3
        andpd   %xmm8, %xmm3
        maxsd   .Ltiny(%rip), %xmm3

        # b = d / den
        movapd  %xmm2, %xmm4
        divsd   %xmm3, %xmm4

        # z = d / (gamma[i] * p[i])
        movsd   40(%rax), %xmm5
        mulsd   32(%rax), %xmm5
        divsd   %xmm5, %xmm2

        # f1 = clamp((0.85 - b) / 0.10, 0, 1)
        movsd   .Lc085(%rip), %xmm6
        subsd   %xmm4, %xmm6
        divsd   .Lc010(%rip), %xmm6
        xorpd   %xmm5, %xmm5
        maxsd   %xmm5, %xmm6
        minsd   %xmm9, %xmm6

        # f2 = min((0.75 - z) / 0.50, 1)
        movsd   .Lc075(%rip), %xmm0
        subsd   %xmm2, %xmm0
        divsd   .Lc050(%rip), %xmm0
        minsd   %xmm9, %xmm0

        # flat = min(max(f1, f2), 1)
        maxsd   %xmm0, %xmm6
        minsd   %xmm9, %xmm6
        movsd   %xmm6, (%rdx,%rcx,8)
        jmp     .Lnext

.Lstore_one:
        movsd   %xmm9, (%rdx,%rcx,8)

.Lnext:
        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size ni_flattening, .-ni_flattening

        .section .note.GNU-stack,"",@progbits
