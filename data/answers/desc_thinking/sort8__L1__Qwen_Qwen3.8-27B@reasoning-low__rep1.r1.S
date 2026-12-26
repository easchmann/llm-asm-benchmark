    .globl sort8
    .type sort8, @function
    .section .note.GNU-stack,"",@progbits
    .text
    .p2align 4

sort8:
    # void sort8(long n, long *a)
    # %rdi = n (positive multiple of 8), %rsi = a
    # Bitonic sorting network for 8 elements via AVX2 SIMD ops.
    #
    # Phase 1: Sort first 4 ascending, last 4 descending (creates bitonic sequence)
    # Phase 2: Bitonic merge to produce fully sorted 8 elements

    movq    %rdi, %rax
    shrq    $3, %rax              # rax = n/8 (number of groups)
    movq    %rsi, %r10            # r10 = a (pointer, advanced per group)
    movq    %rax, %rcx            # rcx = loop counter

.loop:
    # Load 8 consecutive 64-bit integers (two YMM registers)
    vmovdqu (%r10), %ymm0         # ymm0 = [a[0], a[1], a[2], a[3]]
    vmovdqu 32(%r10), %ymm1       # ymm1 = [a[4], a[5], a[6], a[7]]

    # === Phase 1: Create bitonic sequence ===
    # Sort ymm0 ascending, ymm1 descending using 3 rounds of compare-exchange.

    # Step 1: (0,1)↑ (2,3)↑ | (4,5)↓ (6,7)↓
    vpermpd   $0xB1, %ymm0, %ymm2  # [e1,e0,e3,e2]
    vpminsq   %ymm2, %ymm0, %ymm3
    vpmaxsq   %ymm2, %ymm0, %ymm2
    vblendmpd $0x0A, %ymm3, %ymm2, %ymm0

    vpermpd   $0xB1, %ymm1, %ymm4  # [e5,e4,e7,e6]
    vpminsq   %ymm4, %ymm1, %ymm3
    vpmaxsq   %ymm4, %ymm1, %ymm4
    vblendmpd $0x05, %ymm3, %ymm4, %ymm1

    # Step 2: (0,2)↑ (1,3)↑ | (4,6)↓ (5,7)↓
    vpermpd   $0x4E, %ymm0, %ymm2  # [e2,e3,e0,e1]
    vpminsq   %ymm2, %ymm0, %ymm3
    vpmaxsq   %ymm2, %ymm0, %ymm2
    vblendmpd $0x0C, %ymm3, %ymm2, %ymm0

    vpermpd   $0x4E, %ymm1, %ymm4  # [e6,e7,e4,e5]
    vpminsq   %ymm4, %ymm1, %ymm3
    vpmaxsq   %ymm4, %ymm1, %ymm4
    vblendmpd $0x03, %ymm3, %ymm4, %ymm1

    # Step 3: (1,2)↑ | (5,6)↓
    vpermpd   $0xD4, %ymm0, %ymm2  # [e0,e2,e1,e3]
    vpminsq   %ymm2, %ymm0, %ymm3
    vpmaxsq   %ymm2, %ymm0, %ymm2
    vblendmpd $0x04, %ymm3, %ymm2, %ymm0

    vpermpd   $0xD4, %ymm1, %ymm4  # [e4,e6,e5,e7]
    vpminsq   %ymm4, %ymm1, %ymm3
    vpmaxsq   %ymm4, %ymm1, %ymm4
    vblendmpd $0x02, %ymm3, %ymm4, %ymm1

    # === Phase 2: Bitonic merge ===
    # ymm0 is sorted ascending, ymm1 is sorted descending.
    # The concatenation is a bitonic sequence; merge it.

    # Step 4: butterfly compare (0,4)↑ (1,5)↑ (2,6)↑ (3,7)↑
    vpminsq   %ymm1, %ymm0, %ymm2
    vpmaxsq   %ymm1, %ymm0, %ymm1
    vmovdqa   %ymm2, %ymm0

    # Step 5: (0,2)↑ (1,3)↑ on both halves
    vpermpd   $0x4E, %ymm0, %ymm2
    vpminsq   %ymm2, %ymm0, %ymm3
    vpmaxsq   %ymm2, %ymm0, %ymm2
    vblendmpd $0x0C, %ymm3, %ymm2, %ymm0

    vpermpd   $0x4E, %ymm1, %ymm4
    vpminsq   %ymm4, %ymm1, %ymm3
    vpmaxsq   %ymm4, %ymm1, %ymm4
    vblendmpd $0x0C, %ymm3, %ymm4, %ymm1

    # Step 6: (0,1)↑ (2,3)↑ on both halves
    vpermpd   $0xB1, %ymm0, %ymm2
    vpminsq   %ymm2, %ymm0, %ymm3
    vpmaxsq   %ymm2, %ymm0, %ymm2
    vblendmpd $0x0A, %ymm3, %ymm2, %ymm0

    vpermpd   $0xB1, %ymm1, %ymm4
    vpminsq   %ymm4, %ymm1, %ymm3
    vpmaxsq   %ymm4, %ymm1, %ymm4
    vblendmpd $0x0A, %ymm3, %ymm4, %ymm1

    # Store sorted results back
    vmovdqu %ymm0, (%r10)
    vmovdqu %ymm1, 32(%r10)

    addq    $64, %r10
    decq    %rcx
    jnz     .loop

    vzeroupper
    ret
    .size sort8, .-sort8
