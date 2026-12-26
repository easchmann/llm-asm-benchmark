# ============================================================================
#  double nrm2(long n, const double *x)
#
#  System V AMD64 ABI:    rdi = n, rsi = x, result returned in xmm0
#
#  Computes  ||x||_2 = sqrt( sum_i x_i*x_i )  without intermediate overflow
#  or underflow:
#
#        pass 1:   m = max_i |x_i|   (also detects NaN / infinity)
#        pass 2:   s = sum_i (x_i/m)^2
#        returns  m * sqrt(s)
#
#  All intermediate values lie in [0, n], so no square can overflow or
#  underflow, and the final answer is correctly rounded to within a few ulp.
#  IEEE behaviour of the plain formula is preserved: NaN in -> NaN out,
#  infinity in -> +infinity out.  Uses only SSE2/AVX/AVX2 (no callees).
# ============================================================================

        .text
        .p2align 5
        .globl nrm2
        .type nrm2, @function
nrm2:
        testq   %rdi, %rdi
        jle     .Lzero                      # n <= 0 -> 0.0 (defensive)

        vbroadcastsd .Labs_mask(%rip), %ymm12   # |x| in 4 lanes
        vbroadcastsd .Lpinf(%rip), %ymm13       # +Inf in 4 lanes

        # ---------------- pass 1 : m = max |x_i| ----------------
        movq    %rdi, %rcx
        shrq    $2, %rcx                    # number of 4-element blocks
        movq    %rdi, %r9
        andq    $3, %r9                     # tail element count
        xorl    %eax, %eax                  # element index

        vxorpd  %ymm4, %ymm4, %ymm4         # NaN detector
        vxorpd  %ymm5, %ymm5, %ymm5         # running max of |x|

        testq   %rcx, %rcx
        je      .Lp1_tail

        .p2align 5
.Lp1_vec:
        vmovups (%rsi,%rax,8), %ymm0        # v
        vandpd  %ymm12, %ymm0, %ymm1        # |v|
        vcmppd  $3, %ymm0, %ymm0, %ymm2     # unordered (NaN) -> all ones
        vorpd   %ymm4, %ymm2, %ymm4
        vmaxpd  %ymm5, %ymm1, %ymm5         # running max
        addq    $4, %rax
        decq    %rcx
        jnz     .Lp1_vec

.Lp1_tail:
        testq   %r9, %r9
        je      .Lp1_reduce
.Lp1_tail_loop:
        movsd   (%rsi,%rax,8), %xmm0
        ucomisd %xmm0, %xmm0                # PF is set only for NaN
        jp      .Lnan
        andpd   %xmm12, %xmm0               # |v|
        vmaxsd  %xmm5, %xmm0, %xmm5
        addq    $1, %rax
        decq    %r9
        jnz     .Lp1_tail_loop

.Lp1_reduce:
        vptest  %ymm4, %ymm4                # any NaN seen?
        jne     .Lnan

        # 4-lane maximum -> scalar m in xmm5[0]
        vextractf128 $1, %ymm5, %xmm1
        vmaxpd  %xmm1, %xmm5, %xmm5
        vpermilpd $1, %xmm5, %xmm1
        vmaxpd  %xmm1, %xmm5, %xmm5

        ucomisd %xmm13, %xmm5               # m == +inf ?
        je      .Linf
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm5                # m == 0 (all inputs zero)?
        je      .Lzero

        # ---------------- pass 2 : s = sum (x_i/m)^2 ----------------
        vbroadcastsd %xmm5, %ymm10          # m in 4 lanes
        movq    %rdi, %rcx
        shrq    $2, %rcx
        xorl    %eax, %eax
        vxorpd  %ymm0, %ymm0, %ymm0         # 4-lane accumulator

        testq   %rcx, %rcx
        je      .Lp2_tail

        .p2align 5
.Lp2_vec:
        vmovups (%rsi,%rax,8), %ymm1
        vdivpd  %ymm10, %ymm1, %ymm1        # y = v / m
        vmulpd  %ymm1, %ymm1, %ymm1         # y*y
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rax
        decq    %rcx
        jnz     .Lp2_vec

.Lp2_tail:
        movq    %rdi, %r9
        andq    $3, %r9
        je      .Lp2_reduce
.Lp2_tail_loop:
        movsd   (%rsi,%rax,8), %xmm1
        divsd   %xmm5, %xmm1                # y = x / m
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        addq    $1, %rax
        decq    %r9
        jnz     .Lp2_tail_loop

.Lp2_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0         # s in xmm0[0]
        sqrtsd  %xmm0, %xmm0                # sqrt(s)
        mulsd   %xmm5, %xmm0                # m * sqrt(s)
        ret

        # ---------------- special cases ----------------
.Lnan:
        vxorpd  %xmm0, %xmm0, %xmm0
        divsd   %xmm0, %xmm0                # 0.0/0.0 -> quiet NaN
        ret
.Linf:
        movsd   .Lpinf(%rip), %xmm0         # +infinity
        ret
.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0         # +0.0
        ret

        .size nrm2, .-nrm2

        .section .rodata,"a",@progbits
        .align 8
.Labs_mask:
        .quad   0x7FFFFFFFFFFFFFFF
.Lpinf:
        .quad   0x7FF0000000000000
