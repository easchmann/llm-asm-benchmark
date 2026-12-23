# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# Cell layout: 7 doubles (56 bytes) per cell.
# Offsets within a cell: u = +8, p = +32, gamma = +40.
# With %rax pointing at cell j:
#   p[j+1] =  88(%rax)   p[j-1] = -24(%rax)
#   p[j+2] = 144(%rax)   p[j-2] = -80(%rax)
#   u[j+1] =  64(%rax)   u[j-1] = -48(%rax)
#   gamma[j] = 40(%rax)  p[j]   =  32(%rax)

        .text

# FVAL: computes f for the cell pointed to by %rax and leaves it in %xmm1.
# Clobbers %xmm0, %xmm2, %xmm3.
.macro FVAL
        # d1 = |p[j+1] - p[j-1]|
        movsd   88(%rax), %xmm0
        subsd   -24(%rax), %xmm0
        andpd   %xmm8, %xmm0
        # d2 = |p[j+2] - p[j-2]|, then max(d2, 1e-99)
        movsd   144(%rax), %xmm1
        subsd   -80(%rax), %xmm1
        andpd   %xmm8, %xmm1
        maxsd   %xmm9, %xmm1
        # beta = d1 / max(d2, 1e-99)
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        # f0 = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
        movapd  %xmm10, %xmm1
        subsd   %xmm2, %xmm1
        divsd   %xmm11, %xmm1
        minsd   %xmm12, %xmm1
        maxsd   %xmm13, %xmm1
        # z = d1 / (gamma[j] * p[j])
        movsd   40(%rax), %xmm2
        mulsd   32(%rax), %xmm2
        divsd   %xmm2, %xmm0
        # g = min(1, (0.75 - z) / (0.75 - 0.25)); fs = max(f0, g)
        movapd  %xmm14, %xmm2
        subsd   %xmm0, %xmm2
        divsd   %xmm15, %xmm2
        minsd   %xmm12, %xmm2
        maxsd   %xmm2, %xmm1
        # mask = (u[j+1] < u[j-1]); f = mask ? fs : 1
        movsd   64(%rax), %xmm3
        cmpltsd -48(%rax), %xmm3
        andpd   %xmm3, %xmm1
        andnpd  %xmm12, %xmm3
        orpd    %xmm3, %xmm1
.endm

        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        # Load constants.
        movapd  .Labsmask(%rip), %xmm8
        movsd   .Ltiny(%rip), %xmm9
        movsd   .Lc085(%rip), %xmm10
        movsd   .Lc085(%rip), %xmm11
        subsd   .Lc075(%rip), %xmm11        # 0.85 - 0.75 computed in double
        movsd   .Lone(%rip), %xmm12
        xorpd   %xmm13, %xmm13              # 0.0
        movsd   .Lc075(%rip), %xmm14
        movsd   .Lc075(%rip), %xmm15
        subsd   .Lc025(%rip), %xmm15        # 0.75 - 0.25

        # rax -> cell j = -1 (array index 2 -> byte offset 112)
        leaq    112(%rsi), %rax

        FVAL                                # f(-1)
        movapd  %xmm1, %xmm6
        addq    $56, %rax
        FVAL                                # f(0)
        movapd  %xmm1, %xmm7
        addq    $56, %rax                   # rax -> cell 1

.Lloop:
        FVAL                                # f(i+1)
        movapd  %xmm6, %xmm4                # m = f(i-1)
        minsd   %xmm7, %xmm4                # m = min(m, f(i))
        minsd   %xmm1, %xmm4                # m = min(m, f(i+1))
        movsd   %xmm4, (%rdx)
        movapd  %xmm7, %xmm6
        movapd  %xmm1, %xmm7
        addq    $56, %rax
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop

        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
        .double 1e-99
.Lc085:
        .double 0.85
.Lc075:
        .double 0.75
.Lc025:
        .double 0.25
.Lone:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
