    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax          # running sum s = 0
    xorl    %rcx, %rcx          # index i = 0

    # Vectorized part: process 4 elements per iteration using AVX2.
    # Within a 4-lane block [x0,x1,x2,x3] compute the inclusive prefix
    # sums, then add the broadcast running total.
    movq    %rdi, %r8
    andq    $-4, %r8            # r8 = n rounded down to multiple of 4
    testq   %r8, %r8
    jz      .Ltail

    vpxor   %xmm3, %xmm3, %xmm3

.Lloop4:
    vmovdqu (%rsi,%rcx,8), %ymm0        # [x0,x1,x2,x3]

    # step 1: shift lanes right by 1 (toward higher index) and add
    vpermq  $0x90, %ymm0, %ymm1         # [x0,x0,x1,x2]
    vpblendd $0x03, %ymm3, %ymm1, %ymm1 # [0, x0, x1, x2]
    vpaddq  %ymm1, %ymm0, %ymm0         # [x0, x0+x1, x1+x2, x2+x3]

    # step 2: shift lanes right by 2 and add
    vpermq  $0x40, %ymm0, %ymm1         # lanes: [0,0,1,1] -> [y0,y0,y0,y1]
    vpblendd $0x0F, %ymm3, %ymm1, %ymm1 # [0, 0, y0, y1]
    vpaddq  %ymm1, %ymm0, %ymm0         # full inclusive prefix of block

    # add running total broadcast to all lanes
    vmovq   %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rcx,8)

    # new running total = last lane
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %rax

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lloop4

    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
.Lloop1:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop1

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
