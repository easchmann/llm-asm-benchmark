    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # Compute the end of the vectorized portion and the overall keys end.
    movq    %rdx, %rax
    andq    $-4, %rax
    leaq    (%rcx,%rax,8), %r9       # keys + 8*(q rounded down to 4)
    leaq    (%rcx,%rdx,8), %r10      # keys + 8*q
    cmpq    %r9, %rcx
    je      .Ltail_test

    # b = floor(log2(n)) + 1.
    bsrq    %rdi, %r11
    incq    %r11

    # YMM8 = {1, 1, 1, 1}.
    vpcmpeqd %ymm8, %ymm8, %ymm8
    vpsrlq  $63, %ymm8, %ymm8

.Lvector_group:
    vmovdqu (%rcx), %ymm0             # Four keys.
    vpxor   %ymm1, %ymm1, %ymm1       # lo = 0.
    vmovq   %rdi, %xmm2
    vpbroadcastq %xmm2, %ymm2         # hi = n.
    movq    %r11, %rax

.Lvector_search:
    # active = hi > lo.
    vpcmpgtq %ymm1, %ymm2, %ymm4

    # mid = lo + ((hi - lo) >> 1).
    vpsubq  %ymm1, %ymm2, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpaddq  %ymm1, %ymm3, %ymm3

    # Make inactive gather indices zero.
    vpand   %ymm4, %ymm3, %ymm3

    # Gather sorted[mid] for active lanes.  The gather clears YMM7.
    vmovdqa %ymm4, %ymm7
    vpgatherqq %ymm7, (%rsi,%ymm3,8), %ymm5

    # less = active && (sorted[mid] < key), signed comparison.
    vpcmpgtq %ymm5, %ymm0, %ymm6
    vpand   %ymm4, %ymm6, %ymm6

    # For less lanes, lo = mid + 1.
    vpaddq  %ymm8, %ymm3, %ymm9
    vpblendvb %ymm6, %ymm9, %ymm1, %ymm1

    # For active lanes that are not less, hi = mid.
    vpxor   %ymm6, %ymm4, %ymm10
    vpblendvb %ymm10, %ymm3, %ymm2, %ymm2

    subq    $1, %rax
    jne     .Lvector_search

    vmovdqu %ymm1, (%r8)
    addq    $32, %rcx
    addq    $32, %r8
    cmpq    %r9, %rcx
    jne     .Lvector_group

.Ltail_test:
    cmpq    %r10, %rcx
    je      .Ldone

.Lscalar_loop:
    movq    (%rcx), %r9               # key
    xorl    %eax, %eax                # lo = 0
    movq    %rdi, %rdx                # hi = n

.Lscalar_search:
    cmpq    %rdx, %rax
    jge     .Lscalar_store

    movq    %rdx, %r11
    subq    %rax, %r11
    shrq    $1, %r11
    addq    %rax, %r11                # mid = lo + (hi-lo)/2

    # Compare key with sorted[mid], using a signed comparison.
    cmpq    (%rsi,%r11,8), %r9
    jle     .Lscalar_hi

    leaq    1(%r11), %rax             # sorted[mid] < key: lo = mid+1
    jmp     .Lscalar_search

.Lscalar_hi:
    movq    %r11, %rdx                # sorted[mid] >= key: hi = mid
    jmp     .Lscalar_search

.Lscalar_store:
    movq    %rax, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %r10, %rcx
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
