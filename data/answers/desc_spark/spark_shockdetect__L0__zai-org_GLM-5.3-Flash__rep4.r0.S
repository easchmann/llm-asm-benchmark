# spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# System V AMD64 calling convention:
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Computes, for each cell 0 <= i < n:
#   minp = min over cells ii in {i-1,i,i+1} of pressure
#   minc = min over cells ii in {i-1,i,i+1} of sound speed
#   divv = 0.5*(velx(i+1) - velx(i-1))
#   gradp = |0.5*(p(i+1) - p(i-1))|
#   shock[i] = gradp >= 0.5*minp && -(0.1*minc) >= divv
#
# q layout: 7 doubles per cell (density, velx, vely, velz, pressure, gamma, rhoe),
# cell i value v at q[7*(i+1)+v].  All scalar SSE2; no function calls.

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    # keep tiny in xmm7 for the whole routine
    movsd   %xmm0, %xmm7

    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0: nothing to do (defensive)

    movq    %rsi, %r10              # r10 = q + 56*i  (byte pointer)
.Louter:
    # ---- inner scan over ii = i-1 .. i+1 -------------------------------
    movsd   .LC_DBLMAX(%rip), %xmm1 # xmm1 = minp = DBL_MAX
    movsd   .LC_DBLMAX(%rip), %xmm2 # xmm2 = minc = DBL_MAX
    movq    %r10, %r11              # r11 -> cell i-1 (density position)
    movl    $3, %ecx
.Linner:
    movsd   32(%r11), %xmm3         # xmm3 = pressure(ii)
    movsd   40(%r11), %xmm5         # xmm5 = gamma(ii)
    movsd   0(%r11),  %xmm4         # xmm4 = density(ii)
    mulsd   %xmm3, %xmm5            # xmm5 = gamma * p
    maxsd   %xmm7, %xmm4            # xmm4 = (rho > tiny) ? rho : tiny
    movsd   %xmm5, %xmm6
    divsd   %xmm4, %xmm6            # xmm6 = gamma * p / rmax
    sqrtsd  %xmm6, %xmm6            # xmm6 = sound speed c
    minsd   %xmm3, %xmm1            # minp = min(minp, p)
    minsd   %xmm6, %xmm2            # minc = min(minc, c)
    addq    $56, %r11               # advance to next cell
    decl    %ecx
    jnz     .Linner

    # ---- divv = 0.5 * (velx(i+1) - velx(i-1)) --------------------------
    # r10 points at q[7*i] i.e. density of cell i-1 (byte offset 56*i)
    movsd   120(%r10), %xmm3        # velx(i+1):  8*(7*i + 14 + 1)
    subsd   8(%r10), %xmm3          # velx(i-1):  8*(7*i + 1)
    mulsd   .LC_HALF(%rip), %xmm3   # xmm3 = divv

    # ---- gradp = |0.5 * (p(i+1) - p(i-1))| ------------------------------
    movsd   144(%r10), %xmm4        # p(i+1):  byte 8*(7*i + 18)
    subsd   32(%r10), %xmm4         # p(i-1):  byte 8*(7*i + 4)
    mulsd   .LC_HALF(%rip), %xmm4
    andpd   .LC_ABSMASK(%rip), %xmm4    # xmm4 = |gradp|

    # ---- cond1: gradp >= 0.5 * minp ------------------------------------
    movsd   %xmm1, %xmm5
    mulsd   .LC_HALF(%rip), %xmm5
    comisd  %xmm5, %xmm4            # CF=1 iff gradp < 0.5*minp
    movl    $0, %eax
    jb      .Lwrite

    # ---- cond2: -(0.1 * minc) >= divv ----------------------------------
    movsd   %xmm2, %xmm5
    mulsd   .LC_TENTH(%rip), %xmm5
    xorpd   .LC_SIGN(%rip), %xmm5   # xmm5 = -(0.1 * minc)
    comisd  %xmm3, %xmm5            # compares xmm5(neg threshold) vs xmm3(divv)
    movl    $0, %eax
    jb      .Lwrite                 # negth < divv  ->  false
    movl    $1, %eax

.Lwrite:
    movq    %rax, (%rdx)            # shock[i] = result
    addq    $56, %r10               # next cell
    addq    $8, %rdx
    decq    %rdi
    jnz     .Louter
.Ldone:
    ret
    .size   spark_shockdetect, . - spark_shockdetect

    .section .rodata
    .align 16
.LC_ABSMASK:                        # clears the sign bit (abs) for andpd
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LC_SIGN:                           # flips the sign bit (negate) for xorpd
    .quad   0x8000000000000000, 0x8000000000000000
.LC_HALF:
    .quad   0x3fe0000000000000      # +0.5
.LC_TENTH:
    .quad   0x3fb999999999999a      # +0.1
.LC_DBLMAX:
    .quad   0x7fefffffffffffff      # DBL_MAX
