        .text
        .globl  nrm2
        .type   nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x, result in xmm0
nrm2:
        # rax = n & ~3  (number of elements handled by the vector loop)
        movq    %rdi, %rax
        andq    $-4, %rax

        xorq    %rcx, %rcx              # i = 0
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0

        cmpq    %rax, %rcx
        jae     .Lscalar                # n < 4: skip the vector part

.Lvloop:
        vmovupd (%rsi,%rcx,8), %ymm1    # x[i..i+3]
        vmulpd  %ymm1, %ymm1, %ymm1     # squares
        vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvloop

.Lscalar:
        # reduce the four vector lanes into the low lane of xmm0
        vextractf128 $1, %ymm0, %xmm1   # upper 128 bits -> xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     # now 2 lanes
        vpermilpd $1, %xmm0, %xmm1      # swap the two lanes
        vaddsd  %xmm1, %xmm0, %xmm0     # now 1 lane (low)

        cmpq    %rdi, %rcx
        jae     .Lsqrt                  # no scalar tail

.Lsloop:                                # scalar tail: i = rcx .. n-1
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lsloop

.Lsqrt:
        vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt(sum of squares)
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
