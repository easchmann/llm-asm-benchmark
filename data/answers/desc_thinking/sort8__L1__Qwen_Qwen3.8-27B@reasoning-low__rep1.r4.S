    .globl sort8
    .type sort8, @function
    .section .note.GNU-stack,"",@progbits
    .text
    .p2align 4

sort8:
    # void sort8(long n, long *a)
    # %rdi = n (positive multiple of 8), %rsi = a
    # Bitonic sorting network for 8 elements using AVX2.

    movq    %rdi, %rax
    shrq    $3, %rax              # rax = n/8 (number of groups)
    movq    %rsi, %r10            # r10 = pointer to current group
    movq    %rax, %rcx            # rcx = loop counter

.loop:
    # Load 8 consecutive 64-bit integers
    vmovdqu (%r10), %ymm0         # ymm0 = [e0, e1, e2, e3]
    vmovdqu 32(%r10), %ymm1       # ymm1 = [e4, e5, e6, e7]

    # === Phase 1: Sort ymm0 ascending, ymm1 descending ===

    # ymm0 ascending, stage 1: compare-exchange (0,1) and (2,3)
    vpermq   $0xB1, %ymm0, %ymm2
    vpminsq  %ymm2, %ymm0, %ymm3
    vpmaxsq  %ymm2, %ymm0, %ymm2
    vpblendd $0xCC, %ymm3, %ymm2, %ymm0

    # ymm0 ascending, stage 2: compare-exchange (0,2) and (1,3)
    vpermq   $0x4E, %ymm0, %ymm2
    vpminsq  %ymm2, %ymm0, %ymm3
    vpmaxsq  %ymm2, %ymm0, %ymm2
    vpblendd $0xF0, %ymm3, %ymm2, %ymm0

    # ymm0 ascending, stage 3: compare-exchange (1,2)
    vpermq   $0xD8, %ymm0, %ymm2
    vpminsq  %ymm2, %ymm0, %ymm3
    vpmaxsq  %ymm2, %ymm0, %ymm2
    vpblendd $0x30, %ymm3, %ymm2, %ymm0

    # ymm1 descending, stage 1: compare-exchange (0,1) and (2,3)
    vpermq   $0xB1, %ymm1, %ymm4
    vpminsq  %ymm4, %ymm1, %ymm5
    vpmaxsq  %ymm4, %ymm1, %ymm4
    vpblendd $0x33, %ymm5, %ymm4, %ymm1

    # ymm1 descending, stage 2: compare-exchange (0,2) and (1,3)
    vpermq   $0x4E, %ymm1, %ymm4
    vpminsq  %ymm4, %ymm1, %ymm5
    vpmaxsq  %ymm4, %ymm1, %ymm4
    vpblendd $0x0F, %ymm5, %ymm4, %ymm1

    # ymm1 descending, stage 3: compare-exchange (1,2)
    vpermq   $0xD8, %ymm1, %ymm4
    vpminsq  %ymm4, %ymm1, %ymm5
    vpmaxsq  %ymm4, %ymm1, %ymm4
    vpblendd $0x0C, %ymm5, %ymm4, %ymm1

    # === Phase 2: Butterfly merge ===
    vpminsq  %ymm1, %ymm0, %ymm2
    vpmaxsq  %ymm1, %ymm0, %ymm1
    vmovdqa  %ymm2, %ymm0

    # === Phase 3: Sort ymm0 ascending, ymm1 ascending ===

    # ymm0 ascending, stage 1
    vpermq   $0xB1, %ymm0, %ymm2
    vpminsq  %ymm2, %ymm0, %ymm3
    vpmaxsq  %ymm2, %ymm0, %ymm2
    vpblendd $0xCC, %ymm3, %ymm2, %ymm0

    # ymm0 ascending, stage 2
    vpermq   $0x4E, %ymm0, %ymm2
    vpminsq  %ymm2, %ymm0, %ymm3
    vpmaxsq  %ymm2, %ymm0, %ymm2
    vpblendd $0xF0, %ymm3, %ymm2, %ymm0

    # ymm0 ascending, stage 3
    vpermq   $0xD8, %ymm0, %ymm2
    vpminsq  %ymm2, %ymm0, %ymm3
    vpmaxsq  %ymm2, %ymm0, %ymm2
    vpblendd $0x30, %ymm3, %ymm2, %ymm0

    # ymm1 ascending, stage 1
    vpermq   $0xB1, %ymm1, %ymm4
    vpminsq  %ymm4, %ymm1, %ymm5
    vpmaxsq  %ymm4, %ymm1, %ymm4
    vpblendd $0xCC, %ymm5, %ymm4, %ymm1

    # ymm1 ascending, stage 2
    vpermq   $0x4E, %ymm1, %ymm4
    vpminsq  %ymm4, %ymm1, %ymm5
    vpmaxsq  %ymm4, %ymm1, %ymm4
    vpblendd $0xF0, %ymm5, %ymm4, %ymm1

    # ymm1 ascending, stage 3
    vpermq   $0xD8, %ymm1, %ymm4
    vpminsq  %ymm4, %ymm1, %ymm5
    vpmaxsq  %ymm4, %ymm1, %ymm4
    vpblendd $0x30, %ymm5, %ymm4, %ymm1

    # Store sorted results
    vmovdqu %ymm0, (%r10)
    vmovdqu %ymm1, 32(%r10)

    addq    $64, %r10
    decq    %rcx
    jnz     .loop

    vzeroupper
    ret
    .size sort8, .-sort8
