    .text
    .globl lower_bound
    .type lower_bound, @function
    .p2align 4
lower_bound:
    pushq   %rbx

    xorl    %r9d, %r9d              # t = 0
    movq    %rdx, %r10
    andq    $-4, %r10               # vec_end = q & ~3

    cmpq    %r10, %r9
    jge     .Lscalar_test

    .p2align 4
.Lvector_outer:
    vmovdqu (%rcx,%r9,8), %ymm0     # four keys
    vpxor   %ymm1, %ymm1, %ymm1     # lo = 0
    vmovq   %rdi, %xmm6
    vpbroadcastq %xmm6, %ymm2       # hi = n

    .p2align 4
.Lvector_search:
    # active = hi > lo, using signed 64-bit comparisons
    vpcmpgtq %ymm1, %ymm2, %ymm4
    vptest  %ymm4, %ymm4
    jz      .Lvector_store

    # mid = lo + ((hi - lo) >> 1)
    vpsubq  %ymm1, %ymm2, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpaddq  %ymm1, %ymm3, %ymm3

    # Gather only active lanes.  Inactive lanes may have mid == n.
    vmovdqa %ymm4, %ymm6
    vpxor   %ymm5, %ymm5, %ymm5
    vpgatherqq %ymm6, (%rsi,%ymm3,8), %ymm5

    # right = active && (key > sorted[mid])
    vpcmpgtq %ymm5, %ymm0, %ymm5
    vpand   %ymm4, %ymm5, %ymm5

    # left = active && !right
    vpandn  %ymm4, %ymm5, %ymm6

    # hi = left ? mid : hi
    vpxor   %ymm2, %ymm3, %ymm7
    vpand   %ymm6, %ymm7, %ymm7
    vpxor   %ymm7, %ymm2, %ymm2

    # lo = right ? mid + 1 : lo
    vpcmpeqd %ymm7, %ymm7, %ymm7    # all qwords are -1
    vpsubq  %ymm7, %ymm3, %ymm7     # mid - (-1) = mid + 1
    vpxor   %ymm1, %ymm7, %ymm7
    vpand   %ymm5, %ymm7, %ymm7
    vpxor   %ymm7, %ymm1, %ymm1

    jmp     .Lvector_search

.Lvector_store:
    vmovdqu %ymm1, (%r8,%r9,8)
    addq    $4, %r9
    cmpq    %r10, %r9
    jl      .Lvector_outer

.Lscalar_test:
    cmpq    %rdx, %r9
    jge     .Ldone

    movq    (%rcx,%r9,8), %rbx      # key
    xorl    %r10d, %r10d            # lo = 0
    movq    %rdi, %r11              # hi = n

    .p2align 4
.Lscalar_search:
    cmpq    %r11, %r10
    jge     .Lscalar_store

    movq    %r11, %rax
    subq    %r10, %rax
    shrq    $1, %rax
    addq    %r10, %rax              # mid

    cmpq    %rbx, (%rsi,%rax,8)
    jl      .Lscalar_right           # sorted[mid] < key

    movq    %rax, %r11              # hi = mid, including equality
    jmp     .Lscalar_search

.Lscalar_right:
    leaq    1(%rax), %r10           # lo = mid + 1
    jmp     .Lscalar_search

.Lscalar_store:
    movq    %r10, (%r8,%r9,8)
    incq    %r9
    jmp     .Lscalar_test

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
