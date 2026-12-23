# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
#
# IMPORTANT: the specification defines an exact evaluation order:
#     s <- s + x[i]*y[i]  for i = 0..n-1, with s starting at 0.
# To reproduce that rounding bit-for-bit, the result is accumulated in ONE
# scalar register, adding the products strictly in index order.  The vector
# multiply (vmulpd) is lane-wise, so each lane result is bit-identical to a
# scalar mulsd; only the additions are done scalar, in order.

    .text
    .globl  dot
    .type   dot, @function

dot:
    # s = 0  (VEX-128 form zeroes the full ymm0)
    vxorpd  %xmm0, %xmm0, %xmm0

    # ---- main loop: 4 doubles per iteration ----
    cmp     $4, %rdi
    jb      .Lscalar

.Lloop4:
    vmovupd    (%rsi), %ymm1               # x[i..i+3]
    vmovupd    (%rdx), %ymm2               # y[i..i+3]
    vmulpd     %ymm2, %ymm1, %ymm1         # lanes: p3|p2|p1|p0
    add        $32, %rsi
    add        $32, %rdx

    vaddsd     %xmm1, %xmm0, %xmm0         # s += p0 (low qword of xmm1)
    vpermilpd  $1, %xmm1, %xmm2            # xmm2 low qword = p1
    vaddsd     %xmm2, %xmm0, %xmm0         # s += p1
    vextractf128 $1, %ymm1, %xmm2           # xmm2 = p3 | p2
    vaddsd     %xmm2, %xmm0, %xmm0         # s += p2 (low qword)
    vpermilpd  $1, %xmm2, %xmm2            # xmm2 low qword = p3
    vaddsd     %xmm2, %xmm0, %xmm0         # s += p3

    sub        $4, %rdi
    cmp        $4, %rdi
    jae        .Lloop4

    # ---- scalar tail: one double per iteration, same order (SSE2) ----
.Lscalar:
    test    %rdi, %rdi
    jz      .Ldone

.Lloop1:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1                    # x[i] * y[i]
    addsd   %xmm1, %xmm0                    # s += product (in order)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lloop1

.Ldone:
    # xmm0 holds the result; clear stale upper YMM state before returning.
    vzeroupper
    ret

    .size   dot, .-dot
