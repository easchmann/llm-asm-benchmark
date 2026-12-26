# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# System V AMD64 ABI:
#   rdi = n
#   rsi = q
#   xmm0 = tiny
#   rdx = shock
#
# Cell i value v: q[7*(i+1)+v]. Cell -1 is at q[0], cell n at q[7*(n+1)].
# For loop index i (0..n-1) define base = 7*i doubles (= 56*i bytes):
#   cell i-1 -> base+0 .. base+6
#   cell i   -> base+7 .. base+13
#   cell i+1 -> base+14.. base+20
# Offsets (in doubles) used for cell (base + k):
#   k=0  rho, k=1 u, k=4 p, k=5 gamma  -> byte offsets 8*k added on (%rsi,%rcx,8),
#   where rcx = 7*i.
#
# Conditions (multiplying the spec by 2, exact since factors are 0.5 / *2):
#   (1) |p(i+1) - p(i-1)| >= min(p(i-1), p(i), p(i+1))
#   (2) (u(i+1) - u(i-1)) <= -0.2 * cs_min,
#       cs(cell) = sqrt(gamma(cell)*p(cell)/rho(cell)), rho clipped to tiny from below.

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    test    %rdi, %rdi
    jle     .Ldone

    movsd   .Lc02(%rip), %xmm8          # xmm8  = 0.2
    movapd  .Labs(%rip), %xmm14         # xmm14 = abs mask

    xor     %eax, %eax                  # i = 0
.Lloop:
    lea     (%rax,%rax,8), %rcx         # rcx = 8*i
    sub     %rax, %rcx                  # rcx = 7*i

    # ---------------- cell i-1 (base + 0) ----------------
    movsd   (%rsi,%rcx,8),  %xmm1       # rho(i-1)
    movsd   8(%rsi,%rcx,8), %xmm10      # u(i-1)
    movsd   32(%rsi,%rcx,8),%xmm2       # p(i-1)
    movsd   40(%rsi,%rcx,8),%xmm3       # gamma(i-1)
    ucomisd %xmm0, %xmm1
    jae     1f                          # rho >= tiny ?
    movapd  %xmm0, %xmm1                # clip rho to tiny
1:
    mulsd   %xmm2, %xmm3                # gamma * p
    divsd   %xmm1, %xmm3                # / rho (clipped)
    movapd  %xmm2, %xmm6                # pmin = p(i-1)
    movapd  %xmm2, %xmm12               # keep p(i-1) for cond1
    sqrtsd  %xmm3, %xmm7                # csmin = c(i-1)

    # ---------------- cell i (base + 7) ----------------
    movsd   56(%rsi,%rcx,8), %xmm1      # rho(i)
    movsd   88(%rsi,%rcx,8), %xmm2      # p(i)
    movsd   96(%rsi,%rcx,8), %xmm3      # gamma(i)
    ucomisd %xmm0, %xmm1
    jae     2f
    movapd  %xmm0, %xmm1
2:
    mulsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm6                # pmin = min(pmin, p(i))
    sqrtsd  %xmm3, %xmm4                # c(i)
    minsd   %xmm4, %xmm7                # csmin = min(csmin, c(i))

    # ---------------- cell i+1 (base + 14) ----------------
    movsd   112(%rsi,%rcx,8), %xmm1     # rho(i+1)
    movsd   120(%rsi,%rcx,8), %xmm11    # u(i+1)
    movsd   144(%rsi,%rcx,8), %xmm2     # p(i+1)
    movsd   152(%rsi,%rcx,8), %xmm3     # gamma(i+1)
    ucomisd %xmm0, %xmm1
    jae     3f
    movapd  %xmm0, %xmm1
3:
    mulsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm6                # pmin = min(pmin, p(i+1))
    sqrtsd  %xmm3, %xmm4                # c(i+1)
    minsd   %xmm4, %xmm7                # csmin = min(csmin, c(i+1))
    movapd  %xmm2, %xmm13               # keep p(i+1)

    # ---------------- condition 1 ----------------
    # |p(i+1) - p(i-1)| >= pmin
    subsd   %xmm12, %xmm13              # p(i+1) - p(i-1)
    andpd   %xmm14, %xmm13              # |dp|
    ucomisd %xmm6, %xmm13
    jb      .Lzero                      # |dp| < pmin -> not a shock

    # ---------------- condition 2 ----------------
    # (u(i+1) - u(i-1)) + 0.2*csmin <= 0
    subsd   %xmm10, %xmm11              # u(i+1) - u(i-1)
    mulsd   %xmm8, %xmm7                # 0.2 * csmin
    addsd   %xmm7, %xmm11
    xorps   %xmm5, %xmm5                # 0.0
    ucomisd %xmm11, %xmm5               # compare 0 with val
    jb      .Lzero                      # 0 < val -> fail

    movq    $1, (%rdx)                  # shock[i] = 1
    jmp     .Lnext
.Lzero:
    movq    $0, (%rdx)                  # shock[i] = 0
.Lnext:
    addq    $8, %rdx                    # next output element
    inc     %rax                        # i++
    cmp     %rdi, %rax
    jb      .Lloop
.Ldone:
    ret

    .section .rodata
    .align 16
.Labs:
    .quad 0x7FFFFFFFFFFFFFFF            # abs mask, low double
    .quad 0x7FFFFFFFFFFFFFFF            # abs mask, high double
    .align 8
.Lc02:
    .double 0.2
