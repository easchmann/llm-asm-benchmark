# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# Cell j's data is at q + 56*(j+3) bytes.
# Field offsets within a cell: u = 8, p = 32, gamma = 40.

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

# Compute the value for the cell that %rax points to. Result goes in %xmm0.
# Clobbers xmm0-xmm7.
.macro  CELLVAL
        # d = |P(j+1) - P(j-1)|
        movsd   88(%rax), %xmm1
        subsd   -24(%rax), %xmm1
        andpd   %xmm15, %xmm1

        # denom = max(|P(j+2) - P(j-2)|, 1e-99)
        movsd   144(%rax), %xmm2
        subsd   -80(%rax), %xmm2
        andpd   %xmm15, %xmm2
        maxsd   TINY(%rip), %xmm2

        # beta = d / denom
        movapd  %xmm1, %xmm3
        divsd   %xmm2, %xmm3

        # z = d / (gamma * P(j))
        movsd   40(%rax), %xmm4
        mulsd   32(%rax), %xmm4
        movapd  %xmm1, %xmm5
        divsd   %xmm4, %xmm5

        # t1 = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
        movapd  %xmm9, %xmm6
        subsd   %xmm3, %xmm6
        divsd   %xmm8, %xmm6
        maxsd   %xmm13, %xmm6
        minsd   %xmm12, %xmm6

        # t2 = min((0.75 - z) / 0.5, 1)
        movapd  %xmm10, %xmm7
        subsd   %xmm5, %xmm7
        divsd   C05(%rip), %xmm7
        minsd   %xmm12, %xmm7

        # t = max(t1, t2)
        maxsd   %xmm7, %xmm6

        # mask = U(j+1) < U(j-1)
        movsd   64(%rax), %xmm0
        cmpltsd -48(%rax), %xmm0

        # v = mask ? t : 1
        movapd  %xmm0, %xmm2
        andpd   %xmm6, %xmm0
        andnpd  %xmm12, %xmm2
        orpd    %xmm2, %xmm0
.endm

spark_flattening:
        movsd   C085(%rip), %xmm9          # 0.85
        movsd   C075(%rip), %xmm10         # 0.75
        movapd  %xmm9, %xmm8
        subsd   %xmm10, %xmm8              # 0.85 - 0.75
        movsd   C1(%rip), %xmm12           # 1.0
        xorpd   %xmm13, %xmm13             # 0.0
        movsd   ABSMASK(%rip), %xmm15      # sign-clearing mask

        leaq    112(%rsi), %rax            # cell j = -1
        CELLVAL
        movapd  %xmm0, %xmm11              # a = v(-1)
        addq    $56, %rax                  # cell j = 0
        CELLVAL
        movapd  %xmm0, %xmm14              # b = v(0)
        addq    $56, %rax                  # cell j = 1

.Lloop:
        CELLVAL                            # c = v(i+1)
        movapd  %xmm11, %xmm1
        minsd   %xmm14, %xmm1
        minsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdx)              # flat[i] = min(a, b, c)
        movapd  %xmm14, %xmm11             # a = b
        movapd  %xmm0, %xmm14              # b = c
        addq    $56, %rax
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop
        ret

        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align  16
ABSMASK:
        .quad   0x7fffffffffffffff, 0
C085:
        .double 0.85
C075:
        .double 0.75
C05:
        .double 0.5
C1:
        .double 1.0
TINY:
        .double 1e-99

        .section .note.GNU-stack,"",@progbits
