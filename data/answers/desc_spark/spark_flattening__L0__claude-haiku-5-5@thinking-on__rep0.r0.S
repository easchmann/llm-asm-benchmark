# spark_flattening: x86-64 GNU as, AT&T syntax, System V ABI
#   rdi = n (long), rsi = q (const double *), rdx = flat (double *)
#
# g(ii) = the per-cell factor f computed for index ii. flat[i] is the
# min of 1.0 and g(i-1), g(i), g(i+1), taken in the same order as the C
# code. g values are kept in a sliding window of three XMM registers, so
# each g is computed once. Min/max use MINSD/MAXSD, whose operand order
# matches the C ternaries exactly, including for NaN.

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

# GCOMP: computes g(ii) for the cell ii whose data starts at (%rax).
#   Result in %xmm0. Clobbers %xmm1-%xmm10. Preserves %xmm11 (abs mask).
#   Cell layout: DENS 0, VELX 8, VELY 16, VELZ 24, PRES 32, GAMC 40, RHOE 48.
#   Offsets from cell ii: ii+1 is +56, ii-1 is -56, ii+2 is +112, ii-2 is -112.
.macro GCOMP
        movsd   88(%rax), %xmm1         # P(ii+1)
        subsd   -24(%rax), %xmm1        # dp = P(ii+1) - P(ii-1)
        movsd   144(%rax), %xmm2        # P(ii+2)
        subsd   -80(%rax), %xmm2        # dp2 = P(ii+2) - P(ii-2)
        andpd   %xmm11, %xmm1           # ad = |dp|
        andpd   %xmm11, %xmm2           # ad2 = |dp2|
        movapd  %xmm2, %xmm3
        maxsd   c_tiny(%rip), %xmm3     # den = ad2 > 1e-99 ? ad2 : 1e-99
        movapd  %xmm1, %xmm4            # keep ad for z
        divsd   %xmm3, %xmm1            # beta = ad / den
        movsd   40(%rax), %xmm5         # GAMC(ii)
        mulsd   32(%rax), %xmm5         # GAMC(ii) * PRES(ii)
        movapd  %xmm4, %xmm6
        divsd   %xmm5, %xmm6            # z = ad / (GAMC * PRES)
        movsd   c_085(%rip), %xmm7
        subsd   %xmm1, %xmm7            # 0.85 - beta
        divsd   c_W(%rip), %xmm7        # f = (0.85 - beta) / (0.85 - 0.75)
        minsd   c_one(%rip), %xmm7      # f = f < 1.0 ? f : 1.0
        maxsd   c_zero(%rip), %xmm7     # f = f > 0.0 ? f : 0.0
        movsd   64(%rax), %xmm8         # VELX(ii+1)
        movsd   -48(%rax), %xmm9        # VELX(ii-1)
        comisd  %xmm8, %xmm9            # flags from VELX(ii-1) vs VELX(ii+1)
        jbe     .Lelse\@                # not (VELX(ii+1) < VELX(ii-1)), NaN included
        movsd   c_075(%rip), %xmm10
        subsd   %xmm6, %xmm10           # 0.75 - z
        divsd   c_half(%rip), %xmm10    # fz = (0.75 - z) / (0.75 - 0.25)
        minsd   c_one(%rip), %xmm10     # fz = fz < 1.0 ? fz : 1.0
        maxsd   %xmm10, %xmm7           # f = f > fz ? f : fz
        jmp     .Ldone\@
.Lelse\@:
        movsd   c_one(%rip), %xmm7      # f = 1.0
.Ldone\@:
        movapd  %xmm7, %xmm0
.endm

spark_flattening:
        # abs mask: all lanes 0x7FFFFFFFFFFFFFFF
        pcmpeqd %xmm11, %xmm11
        psrlq   $1, %xmm11

        # g(-1), g(0), g(1) -> xmm12, xmm13, xmm14
        leaq    112(%rsi), %rax         # cell -1: q + 7*2*8
        GCOMP
        movapd  %xmm0, %xmm12
        leaq    168(%rsi), %rax         # cell 0: q + 7*3*8
        GCOMP
        movapd  %xmm0, %xmm13
        leaq    224(%rsi), %rax         # cell 1: q + 7*4*8
        GCOMP
        movapd  %xmm0, %xmm14

        leaq    280(%rsi), %r9          # pointer to cell 2 (next g to compute)
        xorl    %ecx, %ecx              # i = 0

.Lloop:
        # m = min(1.0, g(i-1), g(i), g(i+1)), in the C evaluation order
        movsd   c_one(%rip), %xmm0
        minsd   %xmm12, %xmm0
        minsd   %xmm13, %xmm0
        minsd   %xmm14, %xmm0
        movsd   %xmm0, (%rdx,%rcx,8)   # flat[i] = m

        incq    %rcx
        cmpq    %rdi, %rcx
        je      .Lret                   # i+1 == n: no further g needed

        # slide the window, then compute g(i+2)
        movapd  %xmm13, %xmm12
        movapd  %xmm14, %xmm13
        movq    %r9, %rax
        GCOMP
        movapd  %xmm0, %xmm14
        addq    $56, %r9
        jmp     .Lloop

.Lret:
        ret

        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align  8
c_085:  .double 0.85
c_075:  .double 0.75
# 0.85 - 0.75 in double arithmetic (exact): 0x3FB9999999999998
c_W:    .quad   0x3FB9999999999998
c_half: .double 0.5
c_one:  .double 1.0
c_zero: .double 0.0
c_tiny: .double 1e-99

        .section .note.GNU-stack,"",@progbits
