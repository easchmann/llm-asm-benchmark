        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # n
        movq    %rsi, %r13              # sorted
        movq    %rdx, %r14              # q
        movq    %rcx, %r15              # keys
        movq    %r8,  %rbx              # idx
        xorl    %ebp, %ebp              # t = 0

        movq    %r14, %r10
        andq    $-4, %r10               # q_vec = q rounded down to 4
        testq   %r10, %r10
        jz      .Lscalar_test

        # YMM10 = {1, 1, 1, 1}, YMM11 = {n, n, n, n}.
        vpcmpeqd %ymm10, %ymm10, %ymm10
        vpsrlq  $63, %ymm10, %ymm10
        vmovq   %r12, %xmm2
        vpbroadcastq %xmm2, %ymm11

.Lvector_group:
        vmovdqu (%r15,%rbp,8), %ymm0    # four keys
        vpxor   %ymm1, %ymm1, %ymm1     # lo = 0
        vmovdqa %ymm11, %ymm2           # hi = n

.Lvector_search:
        # active = (hi > lo), using signed 64-bit comparisons.
        vpcmpgtq %ymm1, %ymm2, %ymm5
        vptest  %ymm5, %ymm5
        jz      .Lvector_store

        # mid = lo + ((hi - lo) >> 1).
        vpsubq  %ymm1, %ymm2, %ymm3
        vpsrlq  $1, %ymm3, %ymm3
        vpaddq  %ymm1, %ymm3, %ymm3

        # Gather sorted[mid] only for active lanes.  The gather clears
        # its mask operand, so use a copy of the active mask.
        vmovdqa %ymm5, %ymm7
        vpgatherqq %ymm7, (%r13,%ymm3,8), %ymm4

        # right = active && (sorted[mid] < key).
        vpcmpgtq %ymm4, %ymm0, %ymm6
        vpand   %ymm5, %ymm6, %ymm6

        # left = active && !right.  Since right is a subset of active,
        # XOR produces exactly active && !right.
        vpxor   %ymm6, %ymm5, %ymm8

        # Select lo = mid + 1 in right lanes, preserving other lanes.
        vpaddq  %ymm10, %ymm3, %ymm7
        vpxor   %ymm1, %ymm7, %ymm9
        vpand   %ymm6, %ymm9, %ymm9
        vpxor   %ymm9, %ymm1, %ymm1

        # Select hi = mid in left lanes, preserving other lanes.
        vpxor   %ymm2, %ymm3, %ymm9
        vpand   %ymm8, %ymm9, %ymm9
        vpxor   %ymm9, %ymm2, %ymm2

        jmp     .Lvector_search

.Lvector_store:
        vmovdqu %ymm1, (%rbx,%rbp,8)
        addq    $4, %rbp
        cmpq    %r10, %rbp
        jb      .Lvector_group

.Lscalar_test:
        cmpq    %r14, %rbp
        jae     .Ldone

        movq    (%r15,%rbp,8), %r11     # key
        xorl    %r8d, %r8d              # lo = 0
        movq    %r12, %r9               # hi = n

.Lscalar_search:
        cmpq    %r9, %r8
        jae     .Lscalar_store

        movq    %r9, %r10
        subq    %r8, %r10
        shrq    $1, %r10
        addq    %r8, %r10               # mid

        movq    (%r13,%r10,8), %rax
        cmpq    %r11, %rax
        jl      .Lscalar_right           # sorted[mid] < key, signed

        movq    %r10, %r9               # hi = mid
        jmp     .Lscalar_search

.Lscalar_right:
        leaq    1(%r10), %r8            # lo = mid + 1
        jmp     .Lscalar_search

.Lscalar_store:
        movq    %r8, (%rbx,%rbp,8)
        incq    %rbp
        jmp     .Lscalar_test

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
