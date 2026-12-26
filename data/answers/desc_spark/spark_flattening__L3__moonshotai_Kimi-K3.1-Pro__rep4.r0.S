        .section .rodata
        .p2align 4
.Labs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lone:
        .double 1.0
.Ltiny:
        .double 1e-99
.Lconst_085:
        .double 0.85
.Lconst_075:
        .double 0.75
.Lconst_01:
        .double 0.1
.Lconst_05:
        .double 0.5

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        # Each cell occupies 56 bytes.  r8 initially addresses cell j = -1,
        # the first j needed for i = 0 (stored cell index 2).
        leaq    112(%rsi), %r8
        xorpd   %xmm6, %xmm6              # constant 0.0

.Louter_loop:
        movsd   .Lone(%rip), %xmm7        # minimum of the three values
        movq    %r8, %r10                 # address of current cell j
        movl    $3, %ecx

.Linner_loop:
        # Compute only when u[j+1] < u[j-1]; otherwise the value is 1
        # and therefore cannot reduce the running minimum.
        movsd   64(%r10), %xmm0           # u[j+1]
        ucomisd -48(%r10), %xmm0          # compare with u[j-1]
        jp      .Lvalue_is_one
        jae     .Lvalue_is_one

        # xmm1 = d = abs(p[j+1] - p[j-1])
        movsd   88(%r10), %xmm1
        subsd   -24(%r10), %xmm1
        andpd   .Labs_mask(%rip), %xmm1

        # xmm2 = max(abs(p[j+2] - p[j-2]), 1e-99)
        movsd   144(%r10), %xmm2
        subsd   -80(%r10), %xmm2
        andpd   .Labs_mask(%rip), %xmm2
        maxsd   .Ltiny(%rip), %xmm2

        movsd   %xmm1, %xmm3              # preserve d for z
        divsd   %xmm2, %xmm1              # beta = d / denominator

        # a = clamp((0.85 - beta) / 0.1, 0, 1)
        movsd   .Lconst_085(%rip), %xmm2
        subsd   %xmm1, %xmm2
        divsd   .Lconst_01(%rip), %xmm2
        maxsd   %xmm6, %xmm2
        minsd   .Lone(%rip), %xmm2

        # z = d / (gamma[j] * p[j])
        movsd   32(%r10), %xmm4
        mulsd   40(%r10), %xmm4
        divsd   %xmm4, %xmm3

        # b = min((0.75 - z) / 0.5, 1)
        movsd   .Lconst_075(%rip), %xmm5
        subsd   %xmm3, %xmm5
        divsd   .Lconst_05(%rip), %xmm5
        minsd   .Lone(%rip), %xmm5

        # Value for this j, then update the minimum over the three j's.
        maxsd   %xmm5, %xmm2
        minsd   %xmm2, %xmm7

.Lvalue_is_one:
        addq    $56, %r10
        decl    %ecx
        jne     .Linner_loop

        movsd   %xmm7, (%rdx)
        addq    $8, %rdx
        addq    $56, %r8                  # next i starts at the next j
        decq    %rdi
        jne     .Louter_loop

        ret
        .size   spark_flattening, .-spark_flattening

        .section .note.GNU-stack,"",@progbits
