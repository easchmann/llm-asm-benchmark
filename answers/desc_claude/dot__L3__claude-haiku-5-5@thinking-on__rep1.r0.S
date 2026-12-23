# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y, result in xmm0
#
# Uses SSE2 only. Four packed accumulators process 8 elements per
# iteration, then a scalar loop handles the remaining 0-7 elements.
# Because of the multiple accumulators, the summation order differs from
# a naive loop, so the rounding can differ slightly.

        .text
        .globl  dot
        .type   dot, @function

dot:
        xorpd   %xmm0, %xmm0            # acc0 = {0, 0}
        xorpd   %xmm1, %xmm1            # acc1 = {0, 0}
        xorpd   %xmm2, %xmm2            # acc2 = {0, 0}
        xorpd   %xmm3, %xmm3            # acc3 = {0, 0}

        movq    %rdi, %r8
        andq    $-8, %r8                # r8 = n rounded down to multiple of 8
        xorq    %rax, %rax              # i = 0

.Lvec_loop:
        cmpq    %r8, %rax
        jae     .Lvec_done

        movupd  (%rsi,%rax,8), %xmm4
        movupd  (%rdx,%rax,8), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm0

        movupd  16(%rsi,%rax,8), %xmm4
        movupd  16(%rdx,%rax,8), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm1

        movupd  32(%rsi,%rax,8), %xmm4
        movupd  32(%rdx,%rax,8), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm2

        movupd  48(%rsi,%rax,8), %xmm4
        movupd  48(%rdx,%rax,8), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm3

        addq    $8, %rax
        jmp     .Lvec_loop

.Lvec_done:
        # Reduce the four accumulators into one scalar in xmm0.
        addpd   %xmm1, %xmm0            # xmm0 = acc0 + acc1
        addpd   %xmm3, %xmm2            # xmm2 = acc2 + acc3
        addpd   %xmm2, %xmm0            # xmm0 = {lane0, lane1}
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1           # xmm1.low = lane1
        addsd   %xmm1, %xmm0            # xmm0.low = lane0 + lane1

        # Scalar tail: remaining elements i .. n-1
.Ltail_loop:
        cmpq    %rdi, %rax
        jae     .Ldone

        movsd   (%rsi,%rax,8), %xmm4
        mulsd   (%rdx,%rax,8), %xmm4
        addsd   %xmm4, %xmm0

        incq    %rax
        jmp     .Ltail_loop

.Ldone:
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
