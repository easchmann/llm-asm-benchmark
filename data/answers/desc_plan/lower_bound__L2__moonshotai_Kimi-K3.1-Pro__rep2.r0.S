        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        # R9 = q rounded down to a multiple of four, R10 = batch index.
        movq    %rdx, %r9
        andq    $-4, %r9
        xorl    %r10d, %r10d
        testq   %r9, %r9
        je      .Ltail_setup

        # YMM9 = four 64-bit ones, YMM11 = zero.
        vpxor   %ymm11, %ymm11, %ymm11
        movl    $1, %eax
        vmovq   %rax, %xmm9
        vpbroadcastq %xmm9, %ymm9

.Lvector_batch:
        # Load keys[t..t+3], then initialize lo = 0 and len = n.
        vmovdqu (%rcx,%r10,8), %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vmovq   %rdi, %xmm2
        vpbroadcastq %xmm2, %ymm2

.Lvector_search:
        # YMM5 = active lanes, i.e. those with len > 0.
        vpcmpgtq %ymm11, %ymm2, %ymm5

        # half = len >> 1; mid = lo + half.
        vpsrlq  $1, %ymm2, %ymm3
        vpaddq  %ymm3, %ymm1, %ymm4

        # Gather sorted[mid] only for active lanes.  The gather may
        # destroy its mask, so use a copy of the active mask.
        vmovdqa %ymm5, %ymm6
        vpgatherqq %ymm6, (%rsi,%ymm4,8), %ymm7

        # Condition: active && sorted[mid] < key.
        # Signed comparison: key > gathered value.
        vpcmpgtq %ymm7, %ymm0, %ymm8
        vpand   %ymm5, %ymm8, %ymm8

        # lo = condition ? mid + 1 : lo, using masked XOR selection.
        vpaddq  %ymm9, %ymm4, %ymm10
        vpxor   %ymm1, %ymm10, %ymm10
        vpand   %ymm8, %ymm10, %ymm10
        vpxor   %ymm10, %ymm1, %ymm1

        # First form candidate_len = len - half - 1.
        vpsubq  %ymm3, %ymm2, %ymm2
        vpsubq  %ymm9, %ymm2, %ymm2

        # len = condition ? candidate_len : half.
        # Inactive lanes have half zero and therefore remain inactive.
        vpxor   %ymm3, %ymm2, %ymm2
        vpand   %ymm8, %ymm2, %ymm2
        vpxor   %ymm3, %ymm2, %ymm2

        # Continue while any lane still has a nonzero length.
        vptest  %ymm2, %ymm2
        jne     .Lvector_search

        vmovdqu %ymm1, (%r8,%r10,8)
        addq    $4, %r10
        cmpq    %r9, %r10
        jne     .Lvector_batch

.Ltail_setup:
        # Handle q % 4 keys with scalar lower-bound searches.
        subq    %r9, %rdx
        leaq    (%rcx,%r9,8), %rcx
        leaq    (%r8,%r9,8), %r8
        testq   %rdx, %rdx
        je      .Lreturn

.Lscalar_key:
        movq    (%rcx), %r11            # key
        xorl    %eax, %eax              # lo = 0
        movq    %rdi, %r9               # hi = n

.Lscalar_search:
        cmpq    %r9, %rax
        je      .Lscalar_store

        # mid = lo + ((hi - lo) >> 1)
        movq    %r9, %r10
        subq    %rax, %r10
        shrq    $1, %r10
        addq    %rax, %r10

        # If sorted[mid] < key, search right; otherwise search left.
        cmpq    %r11, (%rsi,%r10,8)
        jl      .Lscalar_right
        movq    %r10, %r9
        jmp     .Lscalar_search

.Lscalar_right:
        leaq    1(%r10), %rax
        jmp     .Lscalar_search

.Lscalar_store:
        movq    %rax, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        subq    $1, %rdx
        jne     .Lscalar_key

.Lreturn:
        vzeroupper
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
