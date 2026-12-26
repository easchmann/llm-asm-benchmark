# spark_shockdetect - mark cells lying in a shock
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rcx = shock
#
# Per cell i (0..n-1), using cells i-1, i, i+1 (all available via guard cells):
#   cond1: 0.5*|p(i+1) - p(i-1)| >= 0.5*min(p(i-1), p(i), p(i+1))
#          (equivalently |dp| >= pmin; dividing by 2 is exact)
#   cond2: 0.5*(u(i+1) - u(i-1)) <= -0.1*cmin
#          (equivalently du <= -0.2*cmin; multiplying by 2 is exact)
#   c(cell) = sqrt(gamma*p / max(rho, tiny))
#   shock[i] = cond1 && cond2, else 0

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
    .align  16
spark_shockdetect:
    # %xmm7 = tiny (kept throughout)
    movsd   %xmm0, %xmm7
    # %xmm8 = 0.2, %xmm9 = abs mask, %xmm10 = sign flip mask
    movsd   .LC02(%rip), %xmm8
    movaps  .LCABS(%rip), %xmm9
    movaps  .LCNEG(%rip), %xmm10
    # condition flag bytes must have zero upper bits
    xor     %r8d, %r8d
    xor     %r9d, %r9d
    test    %rdi, %rdi
    jz      .Ldone

    # %rsi = base of cell triple (points at cell i-1), advances 56 bytes/cell
    # %rcx = shock output pointer, advances 8 bytes/cell
    # %rdi = remaining cell count
.Lloop:
    # ---------------- pressures ----------------
    movsd   32(%rsi), %xmm0         # p(i-1)
    movsd   88(%rsi), %xmm1         # p(i)
    movsd   144(%rsi), %xmm2        # p(i+1)
    movsd   %xmm0, %xmm3
    minsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3            # %xmm3 = pmin

    # ---------------- sound speed cell i-1 ----------------
    movsd   40(%rsi), %xmm4         # gamma
    mulsd   %xmm0, %xmm4            # gamma*p
    movsd   (%rsi), %xmm5           # rho
    maxsd   %xmm7, %xmm5            # max(rho, tiny)
    divsd   %xmm5, %xmm4
    sqrtsd  %xmm4, %xmm4            # c(i-1)

    # ---------------- sound speed cell i ----------------
    movsd   96(%rsi), %xmm5         # gamma
    mulsd   %xmm1, %xmm5            # gamma*p
    movsd   56(%rsi), %xmm6         # rho
    maxsd   %xmm7, %xmm6
    divsd   %xmm6, %xmm5
    sqrtsd  %xmm5, %xmm5            # c(i)

    # ---------------- sound speed cell i+1 ----------------
    movsd   152(%rsi), %xmm6        # gamma
    mulsd   %xmm2, %xmm6            # gamma*p
    movsd   112(%rsi), %xmm11       # rho
    maxsd   %xmm7, %xmm11
    divsd   %xmm11, %xmm6
    sqrtsd  %xmm6, %xmm6            # c(i+1)

    # ---------------- cmin ----------------
    minsd   %xmm5, %xmm4
    minsd   %xmm6, %xmm4            # %xmm4 = cmin

    # ------- cond2: u(i+1)-u(i-1) <= -0.2*cmin -------
    movsd   %xmm8, %xmm5            # 0.2
    mulsd   %xmm4, %xmm5            # 0.2*cmin
    xorpd   %xmm10, %xmm5           # -0.2*cmin
    movsd   120(%rsi), %xmm6        # u(i+1)
    subsd   8(%rsi), %xmm6          # u(i+1) - u(i-1)
    comisd  %xmm6, %xmm5            # compare threshold with du
    setae   %r9b                    # cond2 = (threshold >= du), i.e. du <= -0.2*cmin

    # ------- cond1: |p(i+1)-p(i-1)| >= pmin -------
    movsd   %xmm2, %xmm4
    subsd   %xmm0, %xmm4            # p(i+1) - p(i-1)
    andpd   %xmm9, %xmm4            # |dp|
    comisd  %xmm3, %xmm4            # compare |dp| with pmin
    setae   %r8b                    # cond1 = (|dp| >= pmin)

    # ---------------- store result ----------------
    and     %r9d, %r8d              # 0 or 1 (upper bits already zero)
    mov     %r8, (%rcx)
    add     $56, %rsi               # next cell triple
    add     $8, %rcx                # next output element
    dec     %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.LC02:
    .double 0.2
.LCABS:
    .quad   0x7fffffffffffffff      # abs mask for low double
    .quad   0x7fffffffffffffff      # abs mask for high double
.LCNEG:
    .quad   0x8000000000000000      # sign flip for low double
    .quad   0x8000000000000000      # sign flip for high double
