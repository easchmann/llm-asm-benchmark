    .text
    .globl prefix_sum
    .type   prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax              # index i
    xorl    %r8d,  %r8d             # running sum (scalar)

    # Need at least 4 elements for the vector path.
    cmpq    $4, %rdi
    jb      .Lscalar

    # vector loop: process 4 longs per iteration
    vpxor   %xmm3, %xmm3, %xmm3     # ymm3 = broadcast of running carry (0)
    movq    %rdi, %r9
    andq    $-4, %r9                # r9 = n rounded down to multiple of 4

    .p2align 4
.Lvec:
    vmovdqu (%rsi,%rax,8), %ymm0    # [a0 a1 a2 a3]

    # In-lane shift by 1 element (8 bytes), zero-filling across the
    # 128-bit lane boundary: use vpermq-free approach.
    # Step 1: x += x shifted by 1 element
    vpslldq $8, %ymm0, %ymm1        # per-lane: [0 a0 | 0 a2]
    vpaddq  %ymm1, %ymm0, %ymm0     # [a0, a0+a1 | a2, a2+a3]

    # Step 2: add the full low lane total to the high lane
    vpermq  $0x44, %ymm0, %ymm1     # low lane -> both lanes: [a0, a0+a1 | a0, a0+a1]
    vpermq  $0xFF, %ymm1, %ymm2     # broadcast (a0+a1) everywhere
    vpxor   %xmm1, %xmm1, %xmm1
    vperm2i128 $0x28, %ymm2, %ymm1, %ymm1  # [0,0 | a0+a1, a0+a1]
    vpaddq  %ymm1, %ymm0, %ymm0     # full 4-wide prefix sum

    # add running carry
    vpaddq  %ymm3, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rax,8)

    # new carry = last element, broadcast
    vpermq  $0xFF, %ymm0, %ymm3

    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lvec

    vmovq   %xmm3, %r8              # running sum back to scalar
    vzeroupper

.Lscalar:
    cmpq    %rdi, %rax
    jae     .Ldone
    .p2align 4
.Ltail:
    addq    (%rsi,%rax,8), %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
