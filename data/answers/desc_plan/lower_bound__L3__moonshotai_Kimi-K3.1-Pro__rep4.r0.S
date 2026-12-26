    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # RDI = n, RSI = sorted, RCX = keys, R8 = idx.
    # R9 is the number of keys still to process.
    movq    %rdx, %r9

    cmpq    $4, %r9
    jb      .Ltail_test

    .p2align 4
.Lvector_batch:
    # YMM2 = four keys, YMM0 = lo = 0, YMM1 = hi = n.
    vmovdqu (%rcx), %ymm2
    vpxor   %ymm0, %ymm0, %ymm0
    vmovq   %rdi, %xmm1
    vpbroadcastq %xmm1, %ymm1

    .p2align 4
.Lvector_search:
    # YMM3 = active mask: hi > lo.
    vpcmpgtq %ymm0, %ymm1, %ymm3
    vptest  %ymm3, %ymm3
    jz      .Lvector_done

    # mid = lo + ((hi - lo) >> 1).
    vpsubq  %ymm0, %ymm1, %ymm4
    vpsrlq  $1, %ymm4, %ymm4
    vpaddq  %ymm0, %ymm4, %ymm4

    # Inactive lanes safely gather sorted[0].
    vpand   %ymm3, %ymm4, %ymm4

    # Gather sorted[mid].  The gather consumes its mask, so recreate it
    # for every iteration.
    vpcmpeqd %ymm6, %ymm6, %ymm6
    vpgatherqq %ymm6, (%rsi,%ymm4,8), %ymm5

    # YMM6 = key > sorted[mid], i.e. sorted[mid] < key.
    vpcmpgtq %ymm5, %ymm2, %ymm6

    # YMM7 = active lanes that move right (lo = mid + 1).
    # YMM6 = active lanes that move left  (hi = mid).
    vpand   %ymm3, %ymm6, %ymm7
    vpxor   %ymm7, %ymm3, %ymm6

    # Select hi = mid on left-moving lanes, leaving every other lane
    # unchanged: hi ^= left_mask & (hi ^ mid).
    vpxor   %ymm1, %ymm4, %ymm5
    vpand   %ymm6, %ymm5, %ymm5
    vpxor   %ymm5, %ymm1, %ymm1

    # Form mid + 1 by subtracting -1.
    vpcmpeqd %ymm8, %ymm8, %ymm8
    vpsubq  %ymm8, %ymm4, %ymm8

    # Select lo = mid + 1 on right-moving lanes.
    vpxor   %ymm0, %ymm8, %ymm5
    vpand   %ymm7, %ymm5, %ymm5
    vpxor   %ymm5, %ymm0, %ymm0

    jmp     .Lvector_search

.Lvector_done:
    vmovdqu %ymm0, (%r8)
    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .Lvector_batch

.Ltail_test:
    testq   %r9, %r9
    jz      .Lreturn

    .p2align 4
.Lscalar_key:
    movq    (%rcx), %rdx           # key
    xorl    %r10d, %r10d           # lo = 0
    movq    %rdi, %r11             # hi = n

.Lscalar_search:
    cmpq    %r11, %r10
    jae     .Lscalar_store

    # mid = lo + ((hi - lo) >> 1).
    movq    %r11, %rax
    subq    %r10, %rax
    shrq    $1, %rax
    addq    %r10, %rax

    # If sorted[mid] >= key, search left; otherwise search right.
    cmpq    %rdx, (%rsi,%rax,8)
    jge     .Lscalar_left
    leaq    1(%rax), %r10
    jmp     .Lscalar_search

.Lscalar_left:
    movq    %rax, %r11
    jmp     .Lscalar_search

.Lscalar_store:
    movq    %r10, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %r9
    jne     .Lscalar_key

.Lreturn:
    vzeroupper
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
