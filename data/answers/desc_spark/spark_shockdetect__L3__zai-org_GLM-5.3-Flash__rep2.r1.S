# spark_shockdetect -- mark cells lying in a shock.
#
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# System V AMD64 argument assignment (per-class register sequences):
#   n     -> %rdi   (1st INTEGER-class arg)
#   q     -> %rsi   (2nd INTEGER-class arg)
#   tiny  -> %xmm0  (1st SSE-class arg; doubles do NOT consume integer regs)
#   shock -> %rdx   (3rd INTEGER-class arg)
#
# q layout: 7 doubles per cell (rho, u, v, w, p, gamma, e);
# value v of cell i is q[7*(i+1)+v]  =>  byte offset 56*(i+1) + 8*v.
# Cells -1..n are stored; cells 0..n-1 are tested, cells -1 and n are guards.
#
# For each cell i in [0, n):
#   shock[i] = 1 iff
#     (1) 0.5*|p(i+1) - p(i-1)| >= 0.5 * min(p(i-1), p(i), p(i+1))
#     (2) 0.5*(u(i+1) - u(i-1)) <= -0.1 * min(c(i-1), c(i), c(i+1))
#   c(j) = sqrt(gamma(j)*p(j) / max(rho(j), tiny))

    .section .rodata
    .p2align 4
.LCabs:                             # absolute-value mask (low lane used)
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .p2align 3
.LChalf:
    .double 0.5
.LCneg01:
    .double -0.1

    .text
    .p2align 4
    .globl spark_shockdetect
    .type  spark_shockdetect, @function
spark_shockdetect:
    endbr64
    testq   %rdi, %rdi              # n >= 1 guaranteed, guard anyway
    jle     .Ldone

    movapd  .LCabs(%rip), %xmm9     # |mask|
    movsd   .LChalf(%rip), %xmm10   # 0.5
    movsd   .LCneg01(%rip), %xmm11  # -0.1
    movsd   %xmm0, %xmm8            # xmm8 = tiny

    # rsi points at q; at iteration i it is advanced so that
    # rsi = q + 56*i = start (in bytes) of cell i-1's record.
    # rdx walks the shock[] output array.
.Lloop:
    # ------------------------------------------------------------------
    # condition 1: |p(i+1) - p(i-1)| >= min(p(i-1), p(i), p(i+1))
    #              (the 0.5 factors on both sides cancel exactly)
    # ------------------------------------------------------------------
    movsd   32(%rsi), %xmm0         # p(i-1)
    movsd   88(%rsi), %xmm1         # p(i)
    movsd  144(%rsi), %xmm2         # p(i+1)
    movapd  %xmm2, %xmm3
    subsd   %xmm0, %xmm3            # p(i+1) - p(i-1)
    andpd   %xmm9, %xmm3            # |dp|
    minsd   %xmm1, %xmm0            # min(p(i-1), p(i))
    minsd   %xmm2, %xmm0            # pmin
    comisd  %xmm3, %xmm0            # compare pmin vs |dp|
    ja      .Lzero                  # pmin > |dp|  -> condition 1 fails

    # ------------------------------------------------------------------
    # sound speeds (densities clamped at tiny)
    # ------------------------------------------------------------------
    # c(i-1)
    movsd    0(%rsi), %xmm4         # rho(i-1)
    maxsd    %xmm8, %xmm4           # max(rho, tiny)
    movsd   40(%rsi), %xmm5         # gamma(i-1)
    mulsd   32(%rsi), %xmm5         # gamma * p
    divsd    %xmm4, %xmm5
    sqrtsd   %xmm5, %xmm5           # c(i-1)

    # c(i)
    movsd   56(%rsi), %xmm6         # rho(i)
    maxsd    %xmm8, %xmm6
    movsd   96(%rsi), %xmm7         # gamma(i)
    mulsd   88(%rsi), %xmm7
    divsd    %xmm6, %xmm7
    sqrtsd   %xmm7, %xmm7           # c(i)

    # c(i+1)
    movsd  112(%rsi), %xmm0         # rho(i+1)
    maxsd    %xmm8, %xmm0
    movsd  152(%rsi), %xmm1         # gamma(i+1)
    mulsd  144(%rsi), %xmm1
    divsd    %xmm0, %xmm1
    sqrtsd   %xmm1, %xmm1           # c(i+1)

    minsd    %xmm7, %xmm5           # min(c(i-1), c(i))
    minsd    %xmm1, %xmm5           # cmin

    # ------------------------------------------------------------------
    # condition 2: 0.5*(u(i+1) - u(i-1)) <= -0.1 * cmin
    # ------------------------------------------------------------------
    movsd  120(%rsi), %xmm2         # u(i+1)
    subsd    8(%rsi), %xmm2         # u(i+1) - u(i-1)
    mulsd   %xmm10, %xmm2           # 0.5 * du
    mulsd   %xmm11, %xmm5           # -0.1 * cmin
    comisd  %xmm5, %xmm2            # compare half_du vs rhs
    ja      .Lzero                  # half_du > rhs -> condition 2 fails

    # both conditions hold
    movq    $1, (%rdx)
    jmp     .Lnxt
.Lzero:
    movq    $0, (%rdx)
.Lnxt:
    addq    $56, %rsi               # advance one cell (7 doubles)
    addq    $8, %rdx                # next output element
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .note.GNU-stack,"",@progbits
