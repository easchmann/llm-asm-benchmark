        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone

        xorl    %eax, %eax              # running sum = 0
        xorq    %rcx, %rcx              # index i = 0

        movq    %rdi, %r8
        andq    $-4, %r8                # r8 = n & ~3  (vector trip count)
        testq   %r8, %r8
        jz      .Lscalar

        vpxor   %xmm3, %xmm3, %xmm3     # all-zero register

.Lvloop:
        vmovdqu (%rsi,%rcx,8), %ymm0    # [x0 x1 x2 x3]

        # inclusive scan over 4 qwords
        # step 1: add value shifted up by 1 element
        vpermq  $0x90, %ymm0, %ymm1     # [x0 x0 x1 x2]
        vpblendd $0x03, %ymm3, %ymm1, %ymm1   # -> [0 x0 x1 x2]
        vpaddq  %ymm1, %ymm0, %ymm0     # [x0, x0+x1, x1+x2, x2+x3]

        # step 2: add value shifted up by 2 elements
        vpermq  $0x44, %ymm0, %ymm1     # [y0 y1 y0 y1]
        vpblendd $0x0F, %ymm3, %ymm1, %ymm1   # -> [0 0 y0 y1]
        vpaddq  %ymm1, %ymm0, %ymm0     # full inclusive scan of the block

        # add running total (broadcast)
        vmovq   %rax, %xmm2
        vpbroadcastq %xmm2, %ymm2
        vpaddq  %ymm2, %ymm0, %ymm0

        vmovdqu %ymm0, (%rdx,%rcx,8)

        # new running sum = last element
        vextracti128 $1, %ymm0, %xmm1
        vpextrq $1, %xmm1, %rax

        addq    $4, %rcx
        cmpq    %r8, %rcx
        jb      .Lvloop

        vzeroupper

.Lscalar:
        cmpq    %rdi, %rcx
        jae     .Ldone
.Lsloop:
        addq    (%rsi,%rcx,8), %rax
        movq    %rax, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lsloop

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
