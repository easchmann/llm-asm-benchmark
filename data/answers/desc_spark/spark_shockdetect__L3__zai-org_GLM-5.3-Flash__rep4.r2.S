# spark_shockdetect — mark cells lying in a shock.
#
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# Per cell i in [0, n):
#   cond1: 0.5*|p(i+1)-p(i-1)| >= 0.5 * min(p(i-1), p(i), p(i+1))
#   cond2: 0.5*(u(i+1)-u(i-1)) <= -0.1 * min(cs(i-1), cs(i), cs(i+1))
#   cs = sqrt(gamma * p / rho), with rho replaced by tiny when rho < tiny.
#   shock[i] = 1 if both hold, else 0.
#
# Cell layout (base of cell j at q + 56*(j+1)): rho+0, u+8, v+16, w+24,
# p+32, gamma+40, e+48.
# Relative to r8 = q + 56*i (base of cell i-1):
#   cell i-1: rho+0    u+8     p+32    gamma+40
#   cell i  : rho+56   u+64    p+88    gamma+96
#   cell i+1: rho+112  u+120   p+144   gamma+152
#
# |d| is formed as max(d, -d) where -d is obtained by the reverse
# subtraction p(i-1)-p(i+1), which is bit-exactly -(p(i+1)-p(i-1))
# because rounding is sign-symmetric. All comparisons/testing use only
# scalar double ops, so no 16-byte alignment constraints apply.

    .section .rodata
    .align 16
.Lneg0p2:
    .double -0.2

    .text
    .globl spark_shockdetect
    .type  spark_shockdetect, @function
spark_shockdetect:
    # %rdi = n, %rsi = q, %xmm0 = tiny, %rdx = shock
    movsd %xmm0, %xmm6           # %xmm6 = tiny
    movsd .Lneg0p2(%rip), %xmm8  # %xmm8 = -0.2
    mov   %rsi, %r8              # %r8 -> rho of cell i-1
    mov   %rdi, %rcx             # iteration counter

.Lloop:
    # ---------------- condition 1: 0.5*|dp| >= 0.5 * pmin ------------------
    movsd   144(%r8), %xmm0      # p(i+1)
    subsd   32(%r8), %xmm0       # d = p(i+1) - p(i-1)
    movsd   32(%r8), %xmm1       # p(i-1)
    subsd   144(%r8), %xmm1      # p(i-1) - p(i+1) = -d exactly
    maxsd   %xmm1, %xmm0         # |d| = max(d, -d)
    movsd   88(%r8), %xmm1       # p(i)
    minsd   32(%r8), %xmm1       # min(p(i), p(i-1))
    minsd   144(%r8), %xmm1      # pmin (all three)
    cmpltsd %xmm1, %xmm0         # mask: |d| < pmin  -> fail
    movq    %xmm0, %rax
    test    %rax, %rax
    jnz     .Lnotshock

    # -------- condition 2: 0.5*du <= -0.1*cmin  (du <= -0.2*cmin) ----------
    movsd   120(%r8), %xmm2      # u(i+1)
    subsd   8(%r8), %xmm2        # du = u(i+1) - u(i-1)

    movsd   %xmm6, %xmm3
    maxsd   (%r8), %xmm3         # rho_eff(i-1) = max(rho, tiny)
    movsd   %xmm6, %xmm4
    maxsd   56(%r8), %xmm4       # rho_eff(i)
    movsd   %xmm6, %xmm5
    maxsd   112(%r8), %xmm5      # rho_eff(i+1)

    movsd   40(%r8), %xmm0       # gamma(i-1)
    mulsd   32(%r8), %xmm0       # gamma * p
    divsd   %xmm3, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, %xmm3         # cs(i-1)

    movsd   96(%r8), %xmm0       # gamma(i)
    mulsd   88(%r8), %xmm0
    divsd   %xmm4, %xmm0
    sqrtsd  %xmm0, %xmm0
    minsd   %xmm0, %xmm3

    movsd   152(%r8), %xmm0      # gamma(i+1)
    mulsd   144(%r8), %xmm0
    divsd   %xmm5, %xmm0
    sqrtsd  %xmm0, %xmm0
    minsd   %xmm0, %xmm3         # cmin

    mulsd   %xmm8, %xmm3         # -0.2 * cmin
    cmpltsd %xmm2, %xmm3         # mask: -0.2*cmin < du  -> fail
    movq    %xmm3, %rax
    test    %rax, %rax
    jnz     .Lnotshock

    movq    $1, (%rdx)
    jmp     .Lnext
.Lnotshock:
    movq    $0, (%rdx)
.Lnext:
    add     $56, %r8
    add     $8, %rdx
    dec     %rcx
    jnz     .Lloop

    ret
    .size spark_shockdetect, .-spark_shockdetect
