/* prefix_sum: computes inclusive prefix sum of n longs.
   void prefix_sum(long n, const long *a, long *out)
   Uses AVX2 to process 4 elements at a time. */

    .text
    .globl prefix_sum

prefix_sum:
    xorl    %ecx, %ecx          # sum = 0
    xorl    %r8d, %r8d          # i = 0
    movq    %rdi, %r9           # n
    movq    %rdi, %r10
    andq    $3, %r10            # remainder = n % 4
    shrq    $2, %r9             # blocks = n / 4

    testq   %r9, %r9
    je      .Ltail

.Lblock_loop:
    # load 4 longs from a[i..i+3]
    vmovdqu (%rsi,%r8,8), %ymm0   # ymm0 = [a0, a1, a2, a3]

    # extract lower and upper 128-bit lanes
    vmovdqa %xmm0, %xmm1          # xmm1 = lower (a0, a1)
    vextracti128 $1, %ymm0, %xmm2 # xmm2 = upper (a2, a3)

    # prefix sum for lower lane
    vmovdqa %xmm1, %xmm3
    psrldq  $8, %xmm3             # [0, a0]
    vpaddq  %xmm3, %xmm1, %xmm1   # [a0, a0+a1]

    # prefix sum for upper lane (relative)
    vmovdqa %xmm2, %xmm4
    psrldq  $8, %xmm4             # [0, a2]
    vpaddq  %xmm4, %xmm2, %xmm2   # [a2, a2+a3]

    # add (a0+a1) to both elements of upper lane
    vpextrq $1, %xmm1, %rax       # rax = a0+a1
    vpbroadcastq %rax, %xmm5      # [a0+a1, a0+a1]
    vpaddq  %xmm5, %xmm2, %xmm2   # [a2+prev, a2+a3+prev]

    # combine lanes into ymm0
    vmovdqa %xmm1, %xmm0          # low lane = xmm1
    vinserti128 $1, %xmm2, %ymm0, %ymm0   # high lane = xmm2

    # add running sum (rcx) to all elements
    vpbroadcastq %rcx, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # store result
    vmovdqu %ymm0, (%rdx,%r8,8)

    # update sum to last element of this block
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %rcx

    addq    $4, %r8
    decq    %r9
    jne     .Lblock_loop

.Ltail:
    # r8 = number of elements already processed (multiple of 4)
    movq    %rdi, %r9
    subq    %r10, %r9             # tail_start = n - remainder
    movq    %r9, %r8
    testq   %r10, %r10
    je      .Ldone

.Ltail_loop:
    movq    (%rsi,%r8,8), %rax
    addq    %rax, %rcx
    movq    %rcx, (%rdx,%r8,8)
    incq    %r8
    decq    %r10
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
