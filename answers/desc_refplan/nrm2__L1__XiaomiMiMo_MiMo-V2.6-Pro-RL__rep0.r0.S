        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x, result returned in xmm0
nrm2:
        vxorpd          %ymm0, %ymm0, %ymm0     # ymm0 = vector accumulator of squares
        movq            %rdi, %rax
        andq            $-4, %rax               # rax = n & -4 (largest multiple of 4 <= n)
        xorl            %ecx, %ecx              # i = 0
        testq           %rax, %rax
        jz              .Lscalar                # fewer than 4 elements: scalar only

        .p2align 4
.Lvector:
        vmovupd         (%rsi,%rcx,8), %ymm1    # load x[i..i+3] (unaligned is fine)
        vmulpd          %ymm1, %ymm1, %ymm1     # x[..] * x[..]
        vaddpd          %ymm1, %ymm0, %ymm0     # accumulate
        addq            $4, %rcx
        cmpq            %rax, %rcx
        jb              .Lvector

        # Horizontal reduction of the 4 lanes of ymm0 into the low lane of xmm0.
        vextractf128    $1, %ymm0, %xmm1        # xmm1 = upper 128 bits
        vaddpd          %xmm1, %xmm0, %xmm0     # low two lanes hold pair sums
        vpermilpd       $1, %xmm0, %xmm1        # swap the two doubles
        vaddsd          %xmm1, %xmm0, %xmm0     # full sum in the low lane

.Lscalar:
        cmpq            %rdi, %rcx
        jae             .Ldone
        .p2align 4
.Lsloop:
        vmovsd          (%rsi,%rcx,8), %xmm1    # x[i]
        vmulsd          %xmm1, %xmm1, %xmm1     # x[i] * x[i]
        vaddsd          %xmm1, %xmm0, %xmm0     # s += x[i] * x[i]
        incq            %rcx
        cmpq            %rdi, %rcx
        jb              .Lsloop

.Ldone:
        vsqrtsd         %xmm0, %xmm0, %xmm0     # sqrt(s) in the low lane
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
