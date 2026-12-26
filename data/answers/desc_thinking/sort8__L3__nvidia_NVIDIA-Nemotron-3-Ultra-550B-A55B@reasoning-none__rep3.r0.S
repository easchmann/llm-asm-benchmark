.section .text
.balign 16
.globl sort8
.type sort8, @function
sort8:
    # void sort8(long n, long *a)
    # RDI = n (positive multiple of 8)
    # RSI = a (pointer to array of longs)

    testq   %rdi, %rdi
    jz      .Ldone

    movq    %rdi, %rcx       # rcx = remaining elements
    movq    %rsi, %r8        # r8 = current pointer

.Lloop_groups:
    # Load 8 elements (64 bytes) from memory
    vmovdqu (%r8), %ymm0

    # Sorting network for 8 elements using AVX2
    # Stage 1: Compare-swap (0,1), (2,3), (4,5), (6,7)
    vmovdqa %ymm0, %ymm1
    vpermq  $0xb1, %ymm0, %ymm2   # swap adjacent 64-bit lanes: [1,0,3,2,5,4,7,6]
    vmaxpd  %ymm2, %ymm1, %ymm3   # max of original and swapped
    vminpd  %ymm2, %ymm1, %ymm0   # min of original and swapped -> ymm0 has stage1 result

    # Stage 2: Compare-swap (0,2), (1,3), (4,6), (5,7) -> stride 2
    vmovdqa %ymm0, %ymm1
    vpermq  $0x4e, %ymm0, %ymm2   # swap lanes 0<->2, 1<->3 within each 128-bit lane
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm0

    # Stage 3: Compare-swap (1,2), (5,6) -> stride 1 inner
    vmovdqa %ymm0, %ymm1
    vpermilpd $0x55, %ymm0, %ymm2 # swap lanes 0<->1, 2<->3 within each 128-bit lane
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm0

    # Stage 4: Compare-swap (2,4), (3,5) -> cross-lane stride 2
    vmovdqa %ymm0, %ymm1
    vperm2f128 $0x11, %ymm0, %ymm0, %ymm2 # swap high/low 128-bit lanes
    vpermilpd $0xaa, %ymm2, %ymm2         # swap 64-bit lanes within each 128-bit lane
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm0

    # Stage 5: Compare-swap (1,4), (3,6) -> cross-lane stride 1 outer
    vmovdqa %ymm0, %ymm1
    vperm2f128 $0x11, %ymm0, %ymm0, %ymm2 # swap high/low 128-bit lanes
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm0

    # Stage 6: Compare-swap (2,3), (6,7) -> final adjacent within lane
    vmovdqa %ymm0, %ymm1
    vpermilpd $0x55, %ymm0, %ymm2 # swap adjacent lanes
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm0

    # Store sorted 8 elements back
    vmovdqu %ymm0, (%r8)

    addq    $8, %r8         # advance pointer by 8 elements
    subq    $8, %rcx        # decrease remaining count
    jnz     .Lloop_groups

.Ldone:
    vzeroupper
    ret

.size sort8, .-sort8
