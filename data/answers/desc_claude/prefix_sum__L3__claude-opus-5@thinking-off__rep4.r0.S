    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax          # running sum = 0
    xorl    %rcx, %rcx          # index i = 0

    # Scalar peel until we have at least 4 elements remaining
    movq    %rdi, %r8
    andq    $-4, %r8            # r8 = n & ~3  (vector limit)
    cmpq    $4, %rdi
    jb      .Ltail

.Lvec:
    # Process 4 longs at a time using AVX2 prefix-sum within the vector,
    # then broadcast-add the running total.
    vmovdqu (%rsi,%rcx,8), %ymm0        # [a0 a1 a2 a3]
    # shift lanes up by 1 (64-bit): ymm1 = [0 a0 a1 a2]
    vpermq  $0x90, %ymm0, %ymm1         # [a0 a0 a1 a2] -> lane0 garbage, fix by blend
    vpxor   %xmm2, %xmm2, %xmm2
    vpblendd $0x03, %ymm2, %ymm1, %ymm1 # zero lowest 64-bit element
    vpaddq  %ymm1, %ymm0, %ymm0         # [a0, a0+a1, a1+a2, a2+a3]
    # shift lanes up by 2: ymm1 = [0 0 s0 s1]
    vpermq  $0x44, %ymm0, %ymm1         # [e0 e1 e0 e1]
    vpblendd $0x0F, %ymm2, %ymm1, %ymm1 # zero lower two elements -> [0 0 e0 e1]
    vpaddq  %ymm1, %ymm0, %ymm0         # full 4-wide prefix sum
    # add running total
    vmovq   %rax, %xmm1
    vpbroadcastq %xmm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rcx,8)
    # new running total = last element
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %rax

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec

    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
.Ltailloop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltailloop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
