    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx
    movq    %rdx, %r9              # R9 = queries remaining

    cmpq    $4, %r9
    jb      .Lremainder_check

    # Constants used by the four-query AVX2 path.
    movq    $1, %rax
    vmovq   %rax, %xmm13
    vpbroadcastq %xmm13, %ymm13    # Four qword lanes equal to 1

    vmovq   %rdi, %xmm14
    vpbroadcastq %xmm14, %ymm14    # Four qword lanes equal to n

.Lvector_block:
    vmovdqu (%rcx), %ymm0          # Four keys
    vpxor   %ymm1, %ymm1, %ymm1    # lo = {0,0,0,0}
    vmovdqa %ymm14, %ymm2          # hi = {n,n,n,n}

.Lvector_search:
    # YMM3 = active mask: hi > lo, using signed qword comparison.
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vptest  %ymm3, %ymm3
    jz      .Lvector_store

    # mid = lo + ((hi - lo) >> 1), independently in each lane.
    vpsubq  %ymm1, %ymm2, %ymm10
    vpsrlq  $1, %ymm10, %ymm10
    vpaddq  %ymm1, %ymm10, %ymm4
    vpaddq  %ymm13, %ymm4, %ymm11  # mid + 1

    # Gather sorted[mid] only for active lanes.  VPGATHERQQ consumes
    # its mask operand, so use a copy of the active mask.
    vpxor   %ymm5, %ymm5, %ymm5
    vmovdqa %ymm3, %ymm8
    vpgatherqq %ymm8, (%rsi,%ymm4,8), %ymm5

    # YMM6 = key > sorted[mid], i.e. sorted[mid] < key.
    vpcmpgtq %ymm5, %ymm0, %ymm6

    # Right-moving lanes are active lanes with sorted[mid] < key.
    # Left-moving lanes are the other active lanes, including equality.
    vpand   %ymm3, %ymm6, %ymm7
    vpxor   %ymm7, %ymm3, %ymm9

    # Select mid+1 into lo on right-moving lanes, without using a blend:
    # lo ^= right_mask & (lo ^ (mid+1)).
    vpxor   %ymm1, %ymm11, %ymm12
    vpand   %ymm7, %ymm12, %ymm12
    vpxor   %ymm12, %ymm1, %ymm1

    # Select mid into hi on left-moving lanes.
    vpxor   %ymm2, %ymm4, %ymm12
    vpand   %ymm9, %ymm12, %ymm12
    vpxor   %ymm12, %ymm2, %ymm2

    jmp     .Lvector_search

.Lvector_store:
    vmovdqu %ymm1, (%r8)
    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .Lvector_block

.Lremainder_check:
    testq   %r9, %r9
    jz      .Ldone

.Lscalar_loop:
    movq    (%rcx), %rdx           # Current key
    xorl    %eax, %eax             # lo = 0
    movq    %rdi, %r10             # hi = n

.Lscalar_search:
    cmpq    %r10, %rax
    jae     .Lscalar_store

    # mid = lo + ((hi - lo) >> 1)
    movq    %r10, %r11
    subq    %rax, %r11
    shrq    $1, %r11
    addq    %rax, %r11

    # Compare sorted[mid] with the key.  This memory-destination CMP
    # computes sorted[mid] - key, so JGE selects hi = mid.
    cmpq    %rdx, (%rsi,%r11,8)
    jge     .Lscalar_move_left

    leaq    1(%r11), %rax          # lo = mid + 1
    jmp     .Lscalar_search

.Lscalar_move_left:
    movq    %r11, %r10             # hi = mid
    jmp     .Lscalar_search

.Lscalar_store:
    movq    %rax, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %r9
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
