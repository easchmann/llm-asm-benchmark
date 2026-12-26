# spark_shockdetect - mark cells lying in a shock
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Per cell i (0..n-1), using cells i-1, i, i+1 (all available thanks to guard cells):
#   cond1: |p(i+1) - p(i-1)| >= min(p(i-1), p(i), p(i+1))
#          (i.e. 0.5*|dp| >= 0.5*pmin, exact power-of-two scaling)
#   cond2: u(i+1) - u(i-1) <= -0.2*cmin
#          (i.e. 0.5*du <= -0.1*cmin, exact power-of-two scaling)
#   c(cell) = sqrt(gamma*p / max(rho, tiny))
#   shock[i] = cond1 && cond2

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
    .align  16
spark_shockdetect:
    # xmm7 = tiny (kept throughout)
    movsd   xmm7, xmm0
    # xmm8 = 0.2, xmm9 = abs mask, xmm10 = sign flip mask
    movsd   xmm8, .LC02(%rip)
    movaps  xmm9, .LCABS(%rip)
    movaps  xmm10, .LCNEG(%rip)
    # condition flag bytes must have zero upper bits
    xor     r8d, r8d
    xor     r9d, r9d
    test    rdi, rdi
    jz      .Ldone

    /* rsi = base of cell triple (points at cell i-1), advances 56 bytes/cell
       rdx = shock output pointer, advances 8 bytes/cell
       rdi = remaining cell count */
.Lloop:
    # ---------------- pressures ----------------
    movsd   xmm0, 32(%rsi)          # p(i-1)
    movsd   xmm1, 88(%rsi)          # p(i)
    movsd   xmm2, 144(%rsi)         # p(i+1)
    movsd   xmm3, xmm0
    minsd   xmm3, xmm1
    minsd   xmm3, xmm2              # xmm3 = pmin

    # ---------------- sound speed cell i-1 ----------------
    movsd   xmm4, 40(%rsi)          # gamma
    mulsd   xmm4, xmm0              # gamma*p
    movsd   xmm5, (%rsi)            # rho
    maxsd   xmm5, xmm7              # max(rho, tiny)
    divsd   xmm4, xmm5
    sqrtsd  xmm4, xmm4              # c(i-1)

    # ---------------- sound speed cell i ----------------
    movsd   xmm5, 96(%rsi)          # gamma
    mulsd   xmm5, xmm1              # gamma*p
    movsd   xmm6, 56(%rsi)          # rho
    maxsd   xmm6, xmm7
    divsd   xmm5, xmm6
    sqrtsd  xmm5, xmm5              # c(i)

    # ---------------- sound speed cell i+1 ----------------
    movsd   xmm6, 152(%rsi)         # gamma
    mulsd   xmm6, xmm2              # gamma*p
    movsd   xmm11, 112(%rsi)        # rho
    maxsd   xmm11, xmm7
    divsd   xmm6, xmm11
    sqrtsd  xmm6, xmm6              # c(i+1)

    # ---------------- cmin ----------------
    minsd   xmm4, xmm5
    minsd   xmm4, xmm6              # xmm4 = cmin

    # ---------------- cond2: u(i+1)-u(i-1) <= -0.2*cmin ----------------
    movsd   xmm5, xmm8              # 0.2
    mulsd   xmm5, xmm4              # 0.2*cmin
    xorpd   xmm5, xmm10             # -0.2*cmin
    movsd   xmm6, 120(%rsi)         # u(i+1)
    subsd   xmm6, 8(%rsi)           # u(i+1) - u(i-1)
    comisd  xmm5, xmm6              # compare -0.2*cmin with du
    setae   r9b                     # cond2 = (negthr >= du)

    # ---------------- cond1: |p(i+1)-p(i-1)| >= pmin ----------------
    movsd   xmm4, xmm2
    subsd   xmm4, xmm0              # p(i+1) - p(i-1)
    andpd   xmm4, xmm9              # |dp|
    comisd  xmm4, xmm3              # compare |dp| with pmin
    setae   r8b                     # cond1 = (|dp| >= pmin)

    # ---------------- store result ----------------
    and     r8d, r9d                # 0 or 1 (upper bits already zero)
    mov     (%rdx), r8
    add     rsi, 56                 # next cell triple
    add     rdx, 8                  # next output element
    dec     rdi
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
