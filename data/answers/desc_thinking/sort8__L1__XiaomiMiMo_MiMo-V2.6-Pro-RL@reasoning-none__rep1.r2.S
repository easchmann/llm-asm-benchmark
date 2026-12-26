    .text
    .globl sort8
    .type sort8, @function
sort8:
    # rdi = n (positive multiple of 8)
    # rsi = a (pointer to long array)

    testq %rdi, %rdi
    jz .done

    movq %rdi, %rcx          # rcx = byte counter (starts at n*8, decrements by 64)
    shlq $3, %rcx            # rcx = n * 8 (total bytes)

.process_group:
    # Load 8 elements (64 bytes) from the end of the array moving backwards
    vmovdqu -64(%rsi, %rcx), %ymm0  # ymm0 = a[i+0..3] (original order)
    vmovdqu -32(%rsi, %rcx), %ymm1  # ymm1 = a[i+4..7] (original order)

    # --- 1. Compare distance 4 (inter-YMM, differences 0-4, 1-5, 2-6, 3-7) ---
    vpminsq %ymm1, %ymm0, %ymm4  # [m04, m15, m26, m37]
    vpmaxsq %ymm1, %ymm0, %ymm5  # [M04, M15, M26, M37]

    vmovdqa %ymm4, %ymm0
    vmovdqa %ymm5, %ymm1

    # --- 2. Compare distance 2 (intra-YMM, differences 0-2, 1-3, 4-6, 5-7) ---
    vpermq $0x4E, %ymm0, %ymm2   # swap 128-bit halves to compare 0-2, 1-3
    vpermq $0x4E, %ymm1, %ymm3   # swap 128-bit halves to compare 4-6, 5-7

    vpminsq %ymm2, %ymm0, %ymm4
    vpmaxsq %ymm2, %ymm0, %ymm5
    vpminsq %ymm3, %ymm1, %ymm6
    vpmaxsq %ymm3, %ymm1, %ymm7

    # Blend using 32-bit dword boundaries matching 64-bit qword boundaries.
    # ymm0 expects [min0, min1, max0, max1] -> mask 0xC (dwords 4, 5, 6, 7)
    vpblendd $0xC, %ymm4, %ymm5, %ymm0
    # ymm1 expects [min4, min5, max4, max5] -> mask 0xC (dwords 4, 5, 6, 7)
    vpblendd $0xC, %ymm6, %ymm7, %ymm1

    # --- 3. Compare distance 1 (adjacent qwords, differences 0-1, 2-3, 4-5, 6-7) ---
    vpermilpd $0x5, %ymm0, %ymm2   # swap adjacent qwords
    vpermilpd $0x5, %ymm1, %ymm3   # swap adjacent qwords

    vpminsq %ymm2, %ymm0, %ymm4
    vpmaxsq %ymm2, %ymm0, %ymm5
    vpminsq %ymm3, %ymm1, %ymm6
    vpmaxsq %ymm3, %ymm1, %ymm7

    # Blend using 32-bit dword boundaries matching 64-bit qword boundaries.
    # ymm0 expects [min0, max0, min1, max1] -> mask 0xA (dwords 1, 3 and 5, 7 = 0xAA in byte)
    # Wait, dword mask 0xA = 1010b means select from ymm5 for qwords 0 and 2.
    # We need lane 1 and 3 to select ymm5. Mask = 0xA bytecode operates as given.
    # Let's explicitly define qword1 & qword3 -> select ymm5.
    # 0xA = 0b1010 selects ymm5 for lanes 1 and 3 (as required).
    vpblendd $0xA, %ymm4, %ymm5, %ymm0
    vpblendd $0xA, %ymm6, %ymm7, %ymm1

StoreBack:
    vmovdqu %ymm0, -64(%rsi, %rcx)
    vmovdqu %ymm1, -32(%rsi, %rcx)

    subq $64, %rcx
    jnz .process_group

    vzeroupper
.done:
    ret
