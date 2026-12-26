/*
 * double nrm2(long n, const double *x);
 *
 * Computes ||x||_2 = sqrt(sum_i x[i]^2) for x with n (>= 1) elements.
 *
 * System V AMD64: n in rdi, x in rsi, result in xmm0.
 * Uses AVX (256-bit packed doubles), no callee-saved registers touched.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        vpxor   %ymm0, %ymm0, %ymm0           # ymm0 = 0 (accumulator for squares)

        movq    %rdi, %rax
        andq    $-4, %rax                     # rax = n & -4  (full vector count)
        xorl    %ecx, %ecx                    # i = 0
        testq   %rax, %rax
        jz      .Lreduce                      # n < 4: nothing to vectorize

        # ---- vector loop: 4 doubles per iteration ----
.Lvloop:
        vmovupd (%rsi,%rcx,8), %ymm1          # ymm1 = x[i..i+3]
        vmulpd  %ymm1, %ymm1, %ymm1           # squares
        vaddpd  %ymm1, %ymm0, %ymm0           # accumulate
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvloop

        # ---- horizontal reduction of the 4 lanes to a scalar ----
.Lreduce:
        vextractf128 $1, %ymm0, %xmm1         # xmm1 = sum of lanes 2,3
        vaddpd  %xmm0, %xmm1, %xmm0           # xmm0 = [l0+l2, l1+l3, -, -]
        vpermilpd $1, %xmm0, %xmm1            # swap the two lanes
        vaddsd  %xmm1, %xmm0, %xmm0           # xmm0 = total sum so far

        # ---- scalar loop for the tail (and for n < 4) ----
.Ltloop:
        cmpq    %rdi, %rcx
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rcx
        jmp     .Ltloop

.Ldone:
        vsqrtsd %xmm0, %xmm0, %xmm0           # sqrt of the low lane
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
