    .text
    .globl sort8
    .type sort8, @function
sort8:
    # rdi = n (positive multiple of 8)
    # rsi = a (pointer to long array)

    testq %rdi, %rdi
    jz .done

    movq %rdi, %rcx
    shlq $3, %rcx            # rcx = total bytes (n * 8), used as byte counter

.process_group:
    # --- Load 8 elements (64 bytes) from the end of the array, moving backwards ---
    vmovdqu -64(%rsi, %rcx), %ymm0  # ymm0 = e0..e3 (128-bit lane: e0, e1)
    vmovdqu -32(%rsi, %rcx), %ymm1  # ymm1 = e4..e7 (128-bit lane: e4, e5)

    # --- Stage 1: compare distance 4 (across ymm0/ymm1) ---
    vpminsq %ymm1, %ymm0, %ymm4
    vpmaxsq %ymm1, %ymm0, %ymm5
    vmovdqa %ymm4, %ymm0
    vmovdqa %ymm5, %ymm1

    # --- Stage 2: compare distance 2 (swap 128-bit halves) ---
    vpermq $0x4E, %ymm0, %ymm2
    vpermq $0x4E, %ymm1, %ymm3

    vpminsq %ymm2, %ymm0, %ymm4
    vpmaxsq %ymm2, %ymm0, %ymm5
    vpminsq %ymm3, %ymm1, %ymm6
    vpmaxsq %ymm3, %ymm1, %ymm7

    # Blend: select mins for qwords 0,1 and maxs for qwords 2,3
    vpblendd $0xC, %ymm4, %ymm5, %ymm0
    vpblendd $0xC, %ymm6, %ymm7, %ymm1

    # --- Stage 3: compare distance 1 (swap adjacent qwords) ---
    vpermilpd $0x5, %ymm0, %ymm2
    vpermilpd $0x5, %ymm1, %ymm3

    vpminsq %ymm2, %ymm0, %ymm4
    vpmaxsq %ymm2, %ymm0, %ymm5
    vpminsq %ymm3, %ymm1, %ymm6
    vpmaxsq %ymm3, %ymm1, %ymm7

    # Blend: select min for qword 0 and 2, max for qword 1 and 3
    vpblendd $0xA, %ymm4, %ymm5, %ymm0
    vpblendd $0xA, %ymm6, %ymm7, %ymm1

    # --- Stage 4: compare distance 1 within 128-bit lanes (final correct step) ---
    # After stage 3 the values in each 128-bit lane are NOT yet fully sorted
    # (stage 2 only ensures the two lanes are sorted locally with a correct
    # split at the lane boundary).  Fix up the two adjacent qwords in each
    # 128-bit lane.
    vpermilpd $0x5, %ymm0, %ymm2
    vpermilpd $0x5, %ymm1, %ymm3

    vpminsq %ymm2, %ymm0, %ymm4
    vpmaxsq %ymm2, %ymm0, %ymm5
    vpminsq %ymm3, %ymm1, %ymm6
    vpmaxsq %ymm3, %ymm1, %ymm7

    vpblendd $0xA, %ymm4, %ymm5, %ymm0
    vpblendd $0xA, %ymm6, %ymm7, %ymm1

store:
    vmovdqu %ymm0, -64(%rsi, %rcx)
    vmovdqu %ymm1, -32(%rsi, %rcx)

    subq $64, %rcx
    jnz .process_group

    vzeroupper
.done:
    ret
