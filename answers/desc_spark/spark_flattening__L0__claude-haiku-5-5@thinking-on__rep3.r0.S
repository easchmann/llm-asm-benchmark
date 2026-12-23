# spark_flattening(long n, const double *q, double *flat)
# x86-64 SysV, GNU as (AT&T syntax). Scalar SSE2 only.
#
# Each cell's factor f(ii) depends only on ii, so f is computed once per
# cell and kept in a rolling window of registers, rather than recomputed
# three times per output cell. The min/max operand order mirrors the C
# ternaries so that results match the reference, including clamping.

    .section .rodata
    .p2align 4
ABSMASK: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
C085:    .double 0.85
C075:    .double 0.75
HALF:    .double 0.5
ONE:     .double 1.0
ZERO:    .double 0.0
TINY:    .double 1e-99

    .text
    .globl spark_flattening
    .type  spark_flattening, @function

# CALC_F base
#   Computes f(ii) where \base points to the primitive cell ii
#   (cell ii is at q + 56*(ii+3)). Result is left in %xmm4.
#   Clobbers %xmm0-%xmm6. Preserves %xmm8-%xmm10 and integer registers.
#   Offsets: cell k is 56 bytes; PRES is at +32, VELX at +8, GAMC at +40.
    .macro CALC_F base
    movsd   88(\base), %xmm0        # P(ii+1)
    subsd   -24(\base), %xmm0       # dp  = P(ii+1) - P(ii-1)
    movsd   144(\base), %xmm1       # P(ii+2)
    subsd   -80(\base), %xmm1       # dp2 = P(ii+2) - P(ii-2)
    andpd   ABSMASK(%rip), %xmm0    # ad  = |dp|
    andpd   ABSMASK(%rip), %xmm1    # ad2 = |dp2|
    maxsd   TINY(%rip), %xmm1       # denom = ad2 > 1e-99 ? ad2 : 1e-99
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # beta = ad / denom
    movsd   40(\base), %xmm3        # GAMC(ii)
    mulsd   32(\base), %xmm3        # GAMC(ii) * PRES(ii)
    divsd   %xmm3, %xmm0            # z = ad / (GAMC*PRES)
    movsd   C085(%rip), %xmm4
    subsd   %xmm2, %xmm4            # 0.85 - beta
    divsd   %xmm10, %xmm4           # f = (0.85 - beta) / (0.85 - 0.75)
    minsd   ONE(%rip), %xmm4        # f = f < 1.0 ? f : 1.0
    maxsd   ZERO(%rip), %xmm4       # f = f > 0.0 ? f : 0.0
    movsd   64(\base), %xmm5        # VELX(ii+1)
    movsd   -48(\base), %xmm6       # VELX(ii-1)
    comisd  %xmm5, %xmm6            # flags from VELX(ii-1) vs VELX(ii+1)
    jbe     .Lone\@                 # not (VELX(ii+1) < VELX(ii-1)) -> f = 1.0
    movsd   C075(%rip), %xmm1
    subsd   %xmm0, %xmm1            # 0.75 - z
    divsd   HALF(%rip), %xmm1       # fz = (0.75 - z) / (0.75 - 0.25)
    minsd   ONE(%rip), %xmm1        # fz = fz < 1.0 ? fz : 1.0
    maxsd   %xmm1, %xmm4            # f = f > fz ? f : fz
    jmp     .Ldone\@
.Lone\@:
    movsd   ONE(%rip), %xmm4
.Ldone\@:
    .endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    # %xmm10 = 0.85 - 0.75 (same IEEE value the C compiler folds)
    movsd   C085(%rip), %xmm10
    subsd   C075(%rip), %xmm10

    # Prime the window: f(-1) -> %xmm8 (P2), f(0) -> %xmm9 (P1)
    leaq    112(%rsi), %r9          # &cell(-1) = q + 56*2
    CALC_F  %r9
    movapd  %xmm4, %xmm8
    addq    $56, %r9
    CALC_F  %r9
    movapd  %xmm4, %xmm9
    addq    $56, %r9                # &cell(1)

    xorl    %r8d, %r8d              # i = 0
.Lloop:
    CALC_F  %r9                     # %xmm4 = f(i+1)
    movapd  %xmm8, %xmm5
    minsd   %xmm9, %xmm5            # min(f(i-1), f(i))
    minsd   %xmm4, %xmm5            # min(..., f(i+1))
    movsd   %xmm5, (%rdx,%r8,8)    # flat[i]
    movapd  %xmm9, %xmm8            # shift window
    movapd  %xmm4, %xmm9
    addq    $56, %r9
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lloop

.Lret:
    ret

    .size spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
