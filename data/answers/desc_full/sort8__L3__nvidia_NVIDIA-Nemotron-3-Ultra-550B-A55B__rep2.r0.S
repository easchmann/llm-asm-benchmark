.section .text
.globl sort8
.type sort8, @function
sort8:
    # rdi = n (multiple of 8), rsi = a (array of long)
    # Loop over blocks of 8 elements (64 bytes)
    movq    %rdi, %rcx            # rcx = n
    shrq    $3, %rcx              # rcx = number of blocks (n/8)
    testq   %rcx, %rcx
    jz      .Lend

.Lloop:
    # Load 8 elements into ymm0 (first 4) and ymm1 (next 4)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # --- sort4 on ymm0 (using ymm10, ymm11, ymm12 as temporaries) ---
    vpermq      $0xB1, %ymm0, %ymm10
    vpminsq     %ymm10, %ymm0, %ymm11
    vpmaxsq     %ymm10, %ymm0, %ymm12
    vunpcklpd   %ymm12, %ymm11, %ymm0

    vpermq      $0x4E, %ymm0, %ymm10
    vpminsq     %ymm10, %ymm0, %ymm11
    vpmaxsq     %ymm10, %ymm0, %ymm12
    vperm2i128  $0x20, %ymm12, %ymm11, %ymm0

    vpermq      $0xD4, %ymm0, %ymm10
    vpminsq     %ymm10, %ymm0, %ymm11
    vpmaxsq     %ymm10, %ymm0, %ymm12
    vperm2i128  $0x30, %ymm12, %ymm11, %ymm0

    # --- sort4 on ymm1 (using same temporaries) ---
    vpermq      $0xB1, %ymm1, %ymm10
    vpminsq     %ymm10, %ymm1, %ymm11
    vpmaxsq     %ymm10, %ymm1, %ymm12
    vunpcklpd   %ymm12, %ymm11, %ymm1

    vpermq      $0x4E, %ymm1, %ymm10
    vpminsq     %ymm10, %ymm1, %ymm11
    vpmaxsq     %ymm10, %ymm1, %ymm12
    vperm2i128  $0x20, %ymm12, %ymm11, %ymm1

    vpermq      $0xD4, %ymm1, %ymm10
    vpminsq     %ymm10, %ymm1, %ymm11
    vpmaxsq     %ymm10, %ymm1, %ymm12
    vperm2i128  $0x30, %ymm12, %ymm11, %ymm1

    # --- Merge the two sorted 4-element vectors (ymm0, ymm1) ---
    vpminsq     %ymm1, %ymm0, %ymm2          # ymm2 = min(ymm0, ymm1)
    vpmaxsq     %ymm1, %ymm0, %ymm3          # ymm3 = max(ymm0, ymm1)

    vperm2i128  $0x20, %ymm3, %ymm2, %ymm4   # ymm4 = [min0, min1, max0, max1]
    vperm2i128  $0x31, %ymm3, %ymm2, %ymm5   # ymm5 = [min2, min3, max2, max3]

    vunpcklpd   %ymm5, %ymm4, %ymm6          # ymm6 = even = [min0, min2, max0, max2]
    vunpckhpd   %ymm5, %ymm4, %ymm7          # ymm7 = odd  = [min1, min3, max1, max3]

    # --- sort4 on ymm6 (even) ---
    vpermq      $0xB1, %ymm6, %ymm10
    vpminsq     %ymm10, %ymm6, %ymm11
    vpmaxsq     %ymm10, %ymm6, %ymm12
    vunpcklpd   %ymm12, %ymm11, %ymm6

    vpermq      $0x4E, %ymm6, %ymm10
    vpminsq     %ymm10, %ymm6, %ymm11
    vpmaxsq     %ymm10, %ymm6, %ymm12
    vperm2i128  $0x20, %ymm12, %ymm11, %ymm6

    vpermq      $0xD4, %ymm6, %ymm10
    vpminsq     %ymm10, %ymm6, %ymm11
    vpmaxsq     %ymm10, %ymm6, %ymm12
    vperm2i128  $0x30, %ymm12, %ymm11, %ymm6

    # --- sort4 on ymm7 (odd) ---
    vpermq      $0xB1, %ymm7, %ymm10
    vpminsq     %ymm10, %ymm7, %ymm11
    vpmaxsq     %ymm10, %ymm7, %ymm12
    vunpcklpd   %ymm12, %ymm11, %ymm7

    vpermq      $0x4E, %ymm7, %ymm10
    vpminsq     %ymm10, %ymm7, %ymm11
    vpmaxsq     %ymm10, %ymm7, %ymm12
    vperm2i128  $0x20, %ymm12, %ymm11, %ymm7

    vpermq      $0xD4, %ymm7, %ymm10
    vpminsq     %ymm10, %ymm7, %ymm11
    vpmaxsq     %ymm10, %ymm7, %ymm12
    vperm2i128  $0x30, %ymm12, %ymm11, %ymm7

    # --- Interleave even and odd to get final sorted order ---
    vunpcklpd   %ymm7, %ymm6, %ymm8          # [e0, o0, e2, o2]
    vunpckhpd   %ymm7, %ymm6, %ymm9          # [e1, o1, e3, o3]

    vperm2i128  $0x20, %ymm9, %ymm8, %ymm0   # ymm0 = [e0, o0, e1, o1]
    vperm2i128  $0x31, %ymm9, %ymm8, %ymm1   # ymm1 = [e2, o2, e3, o3]

    # Store back
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    # Next block
    addq    $64, %rsi
    decq    %rcx
    jnz     .Lloop

.Lend:
    ret
.size sort8, .-sort8
