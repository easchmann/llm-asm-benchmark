# spark_shockdetect - mark cells lying in a shock.
#
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rcx = shock
#
# For each cell i in [0, n):
#   p_j = q[7*(j+1)+4], u_j = q[7*(j+1)+1], g_j = q[7*(j+1)+5], r_j = q[7*(j+1)+0]
#   cond1: 0.5*|p(i+1) - p(i-1)| >= 0.5*min(p(i-1), p(i), p(i+1))
#   cond2: 0.5*(u(i+1) - u(i-1)) <= -0.1*cmin,
#          c_j = sqrt(g_j * p_j / max(r_j, tiny)), cmin = min(c(i-1), c(i), c(i+1))
#   shock[i] = cond1 && cond2 ? 1 : 0
#
# GNU assembler, AT&T syntax, System V x86-64. AVX not required; SSE2 suffices.

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

    .section .rodata
    .align 16
.LC_abs:                            # 16-byte absolute-value mask for andpd
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_half:
    .quad   0x3fe0000000000000      # 0.5
.LC_m0p1:
    .quad   0xbfb999999999999a      # -0.1

    .text
spark_shockdetect:
    # Load loop-invariant constants
    movapd  .LC_abs(%rip),  %xmm14      # |..| mask
    movsd   .LC_half(%rip), %xmm15      # 0.5
    movsd   .LC_m0p1(%rip), %xmm13      # -0.1

    testq   %rdi, %rdi                  # guard against n <= 0
    jle     .Ldone

.Lloop:
    # rsi points at cell (i-1)'s density; stride between cells is 56 bytes.
    # Field offsets from rsi:  cell i-1: 8*v ; cell i: 56+8*v ; cell i+1: 112+8*v
    movsd   32(%rsi),  %xmm1            # p(i-1)
    movsd   88(%rsi),  %xmm2            # p(i)
    movsd   144(%rsi), %xmm3            # p(i+1)
    movsd   8(%rsi),   %xmm4            # u(i-1)
    movsd   120(%rsi), %xmm5            # u(i+1)
    movsd   40(%rsi),  %xmm6            # gamma(i-1)
    movsd   96(%rsi),  %xmm7            # gamma(i)
    movsd   152(%rsi), %xmm8            # gamma(i+1)
    movsd   0(%rsi),   %xmm9            # rho(i-1)
    movsd   56(%rsi),  %xmm10           # rho(i)
    movsd   112(%rsi), %xmm11           # rho(i+1)

    # pmin = min(p(i-1), p(i), p(i+1))
    movapd  %xmm2, %xmm12
    minsd   %xmm1, %xmm12
    minsd   %xmm3, %xmm12

    # Sound speeds (effective density = max(rho, tiny))
    maxsd   %xmm0, %xmm9
    maxsd   %xmm0, %xmm10
    maxsd   %xmm0, %xmm11
    mulsd   %xmm1, %xmm6                # gamma(i-1)*p(i-1)
    divsd   %xmm9, %xmm6
    sqrtsd  %xmm6, %xmm6                # c(i-1)
    mulsd   %xmm2, %xmm7
    divsd   %xmm10, %xmm7
    sqrtsd  %xmm7, %xmm7                # c(i)
    mulsd   %xmm3, %xmm8
    divsd   %xmm11, %xmm8
    sqrtsd  %xmm8, %xmm8                # c(i+1)
    minsd   %xmm7, %xmm6
    minsd   %xmm8, %xmm6                # cmin
    mulsd   %xmm13, %xmm6               # rhs = -0.1 * cmin

    # Condition 2: 0.5*(u(i+1) - u(i-1)) <= -0.1*cmin
    subsd   %xmm4, %xmm5                # u(i+1) - u(i-1)
    mulsd   %xmm15, %xmm5               # 0.5 * (u diff)
    cmplesd %xmm6, %xmm5                # mask: 0.5*udiff <= rhs

    # Condition 1: 0.5*|p(i+1) - p(i-1)| >= 0.5*pmin
    subsd   %xmm1, %xmm3                # p(i+1) - p(i-1)
    andpd   %xmm14, %xmm3               # |dp|
    cmplesd %xmm3, %xmm12               # mask: pmin <= |dp|
    andpd   %xmm12, %xmm5               # combine both conditions

    movmskpd %xmm5, %eax
    andl    $1, %eax                    # low lane sign bit: 1 if shock
    movq    %rax, (%rcx)                # shock[i] = 0 or 1
    addq    $8, %rcx
    addq    $56, %rsi
    decq    %rdi
    jne     .Lloop

.Ldone:
    ret

    .size   spark_shockdetect, .-spark_shockdetect
