# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# System V AMD64 ABI:
#   rdi = n
#   rsi = q
#   xmm0 = tiny
#   rdx = shock
#
# Cell i value v: q[7*(i+1)+v]. Cells -1 .. n are stored consecutively,
# 7 doubles per cell: density, u, v, w, pressure, gamma, internal energy.
#
# For loop index i (0..n-1) the base (in doubles) of cell i-1 is 7*i:
#   cell i-1 -> base+0  .. base+6
#   cell i   -> base+7  .. base+13
#   cell i+1 -> base+14 .. base+20
# So (%rsi,%rcx,8) with rcx = 7*i hits cell i-1 at byte offset 8*v.
#
# Conditions implemented exactly as specified:
#   (1) 0.5*|p(i+1) - p(i-1)| >= 0.5 * min(p(i-1), p(i), p(i+1))
#       i.e.  |p(i+1) - p(i-1)| >= pmin   (the halves cancel)
#   (2) 0.5*(u(i+1) - u(i-1)) <= -0.1 * min(cs(i-1), cs(i), cs(i+1))
#       cs(cell) = sqrt(gamma * pressure / density),
#       density replaced by tiny when density < tiny.

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lc05(%rip), %xmm8          # xmm8  = 0.5
    movsd   .Lc01(%rip), %xmm9          # xmm9  = 0.1
    movapd  .Lmask(%rip), %xmm14        # sign/abs mask

    xorl    %eax, %eax                  # i = 0
.Lloop:
    movq    %rax, %rcx
    salq    $3, %rcx                    # rcx = 8*i
    subq    %rax, %rcx                  # rcx = 7*i  (doubles: base of cell i-1)

    # ---------------- cell i-1 ----------------
    movsd   (%rsi,%rcx,8),   %xmm1      # rho(i-1)
    movsd   8(%rsi,%rcx,8),  %xmm10     # u(i-1)
    movsd   32(%rsi,%rcx,8), %xmm2      # p(i-1)
    movsd   40(%rsi,%rcx,8), %xmm3      # gamma(i-1)
    ucomisd %xmm0, %xmm1
    jae     1f                          # rho >= tiny ?
    movapd  %xmm0, %xmm1                # clip rho to tiny
1:
    movapd  %xmm2, %xmm12               # keep p(i-1)
    movapd  %xmm2, %xmm6                # pmin = p(i-1)
    mulsd   %xmm2, %xmm3                # gamma * p
    divsd   %xmm1, %xmm3                # / rho (clipped)
    sqrtsd  %xmm3, %xmm7                # csmin = cs(i-1)

    # ---------------- cell i ----------------
    movsd   56(%rsi,%rcx,8),  %xmm1     # rho(i)
    movsd   88(%rsi,%rcx,8),  %xmm2     # p(i)
    movsd   96(%rsi,%rcx,8),  %xmm3     # gamma(i)
    ucomisd %xmm0, %xmm1
    jae     2f
    movapd  %xmm0, %xmm1
2:
    mulsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm4                # cs(i)
    minsd   %xmm2, %xmm6                # pmin = min(pmin, p(i))
    minsd   %xmm4, %xmm7                # csmin = min(csmin, cs(i))

    # ---------------- cell i+1 ----------------
    movsd   112(%rsi,%rcx,8),  %xmm1    # rho(i+1)
    movsd   120(%rsi,%rcx,8),  %xmm11   # u(i+1)
    movsd   144(%rsi,%rcx,8),  %xmm2    # p(i+1)
    movsd   152(%rsi,%rcx,8),  %xmm3    # gamma(i+1)
    ucomisd %xmm0, %xmm1
    jae     3f
    movapd  %xmm0, %xmm1
3:
    mulsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm4                # cs(i+1)
    minsd   %xmm2, %xmm6                # pmin = min(pmin, p(i+1))
    minsd   %xmm4, %xmm7                # csmin = min(csmin, cs(i+1))

    # ---------------- condition 1 ----------------
    # 0.5*|p(i+1) - p(i-1)| >= 0.5*pmin   <=>   |dp| >= pmin
    subsd   %xmm12, %xmm2               # p(i+1) - p(i-1)
    andpd   %xmm14, %xmm2               # |dp|
    ucomisd %xmm6, %xmm2                # compare |dp| with pmin
    jb      .Lzero                      # |dp| < pmin -> not a shock

    # ---------------- condition 2 ----------------
    # 0.5*(u(i+1) - u(i-1)) <= -0.1 * csmin
    subsd   %xmm10, %xmm11              # u(i+1) - u(i-1)
    mulsd   %xmm8, %xmm11               # 0.5 * du
    mulsd   %xmm9, %xmm7                # 0.1 * csmin
    xorpd   %xmm14, %xmm7               # -0.1 * csmin
    ucomisd %xmm7, %xmm11               # compare du/2 with -0.1*csmin
    ja      .Lzero                      # du/2 > -0.1*csmin -> not a shock

    movq    $1, (%rdx)                  # shock[i] = 1
    jmp     .Lnext
.Lzero:
    movq    $0, (%rdx)                  # shock[i] = 0
.Lnext:
    addq    $8, %rdx                    # next output element
    incq    %rax                        # i++
    cmpq    %rdi, %rax
    jb      .Lloop
.Ldone:
    ret

    .section .rodata
    .align 16
.Lmask:
    .quad 0x7FFFFFFFFFFFFFFF            # abs/negate mask, low double
    .quad 0x7FFFFFFFFFFFFFFF            # abs/negate mask, high double
    .align 8
.Lc05:
    .double 0.5
.Lc01:
    .double 0.1
