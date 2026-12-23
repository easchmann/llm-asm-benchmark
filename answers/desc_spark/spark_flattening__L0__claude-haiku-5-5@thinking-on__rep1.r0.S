/* spark_flattening: x86-64 System V, GNU as (AT&T syntax)
 *
 * For each output cell i, the value depends only on F(c) for the cells
 * c = i-1, i, i+1. F(c) is computed once per cell and kept in a rolling
 * window of three registers, so each cell's expression is evaluated once.
 *
 * Min/max operand order follows the C ternaries exactly, including the
 * NaN behaviour of MINSD/MAXSD.
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* SPARK_F
 * In:  %r10 = &Q(c,0)  (q + 56*(c+3))
 * Out: %xmm0 = F(c)
 * Clobbers %xmm0-%xmm7, flags.  Preserves %xmm9-%xmm11 and GPRs.
 */
    .macro SPARK_F
    movsd   88(%r10), %xmm0         # P(c+1)
    subsd   -24(%r10), %xmm0        # dp = P(c+1) - P(c-1)
    andpd   .LK_absmask(%rip), %xmm0   # ad = |dp|
    movsd   144(%r10), %xmm1        # P(c+2)
    subsd   -80(%r10), %xmm1        # dp2 = P(c+2) - P(c-2)
    andpd   .LK_absmask(%rip), %xmm1   # ad2 = |dp2|
    maxsd   .LK_tiny(%rip), %xmm1   # ad2 > 1e-99 ? ad2 : 1e-99
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # beta = ad / ad2c
    movsd   40(%r10), %xmm3         # GAMC(c)
    mulsd   32(%r10), %xmm3         # GAMC(c) * PRES(c)
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4            # z = ad / (GAMC*PRES)
    movsd   .LK_085(%rip), %xmm5
    subsd   %xmm2, %xmm5            # 0.85 - beta
    divsd   %xmm9, %xmm5            # f = (0.85 - beta) / (0.85 - 0.75)
    minsd   .LK_one(%rip), %xmm5    # f = f < 1.0 ? f : 1.0
    maxsd   .LK_zero(%rip), %xmm5   # f = f > 0.0 ? f : 0.0
    movsd   -48(%r10), %xmm6        # VELX(c-1)
    comisd  64(%r10), %xmm6         # compare VELX(c-1) with VELX(c+1)
    jbe     .Lelse\@                # taken unless VELX(c+1) < VELX(c-1)
    movsd   .LK_075(%rip), %xmm7
    subsd   %xmm4, %xmm7            # 0.75 - z
    mulsd   .LK_two(%rip), %xmm7    # divide by 0.5 (exact)
    minsd   .LK_one(%rip), %xmm7    # fz = fz < 1.0 ? fz : 1.0
    maxsd   %xmm7, %xmm5            # f = f > fz ? f : fz
    jmp     .Ldone\@
.Lelse\@:
    movsd   .LK_one(%rip), %xmm5    # f = 1.0
.Ldone\@:
    movapd  %xmm5, %xmm0
    .endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    # xmm9 = 0.85 - 0.75, computed at run time (same IEEE result as the
    # compile-time constant in the C source)
    movsd   .LK_085(%rip), %xmm9
    subsd   .LK_075(%rip), %xmm9

    # F(-1)
    leaq    112(%rsi), %r10         # &Q(-1,0) = q + 56*2
    SPARK_F
    movapd  %xmm0, %xmm10           # xmm10 = F(i-1) window entry

    # F(0)
    addq    $56, %r10               # &Q(0,0)
    SPARK_F
    movapd  %xmm0, %xmm11           # xmm11 = F(i) window entry

    xorl    %ecx, %ecx              # i = 0
.Lloop:
    addq    $56, %r10               # &Q(i+1,0)
    SPARK_F                         # xmm0 = F(i+1)

    movsd   .LK_one(%rip), %xmm1    # m = 1.0
    minsd   %xmm10, %xmm1           # m = m < F(i-1) ? m : F(i-1)
    minsd   %xmm11, %xmm1           # m = m < F(i)   ? m : F(i)
    minsd   %xmm0, %xmm1            # m = m < F(i+1) ? m : F(i+1)
    movsd   %xmm1, (%rdx,%rcx,8)    # flat[i] = m

    movapd  %xmm11, %xmm10          # shift window
    movapd  %xmm0, %xmm11

    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Lret:
    ret

    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.LK_absmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
.LK_tiny:
    .double 1e-99
.LK_one:
    .double 1.0
.LK_zero:
    .double 0.0
.LK_two:
    .double 2.0
.LK_085:
    .double 0.85
.LK_075:
    .double 0.75

    .section .note.GNU-stack,"",@progbits
