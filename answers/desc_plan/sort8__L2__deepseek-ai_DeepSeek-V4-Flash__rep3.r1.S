.globl sort8
sort8:
    # rdi = n, rsi = a
    movq    %rdi, %rcx
    shrq    $3, %rcx               # group count = n / 8
    testq   %rcx, %rcx
    jz      .Lend

.Lloop:
    vmovdqu (%rsi), %ymm0           # ymm0 = [a0,a1,a2,a3,a4,a5,a6,a7]

    # --- Sorting network for 8 elements (9 compare-exchange steps) ---
    # Using vpminsq/vpmaxsq (signed 64-bit) and vpermq to align pairs.

    # Step 1: CE(0,1), CE(2,3), CE(4,5), CE(6,7)
    vpermq   $0x4E, %ymm0, %ymm1    # [a2,a3,a0,a1,a6,a7,a4,a5]
    vpminsq  %ymm1, %ymm0, %ymm2    # [min01,min23,min01,min23,min45,min67,min45,min67] (lane-wise)
    vpmaxsq  %ymm1, %ymm0, %ymm3    # [max01,max23,max01,max23,max45,max67,max45,max67]
    # Blend per 64-bit: take min for lanes 0,1 and max for lanes 2,3, etc.
    # Use vpblendd with mask 0x55 (bits: 01 01 01 01) – blend 32-bit chunks.
    vpblendd $0x55, %ymm2, %ymm3, %ymm4   # ymm4 = [min01,min23,max01,max23, min45,min67,max45,max67]

    # Step 2: CE(0,2), CE(1,3), CE(4,6), CE(5,7)
    # Shuffle ymm4 to bring pairs: [a0,a2,a1,a3,a4,a6,a5,a7]
    vpermq   $0xE4, %ymm4, %ymm0    # 0b11100100 -> [0,2,1,3,4,6,5,7]
    vpermq   $0x1B, %ymm4, %ymm1    # [2,0,3,1,6,4,7,5]
    vpminsq  %ymm1, %ymm0, %ymm2
    vpmaxsq  %ymm1, %ymm0, %ymm3
    vpblendd $0x33, %ymm2, %ymm3, %ymm4   # mask 0x33 = 00 11 00 11 -> blend correctly per 64-bit

    # Step 3: CE(0,4), CE(1,5), CE(2,6), CE(3,7)
    vpermq   $0xA5, %ymm4, %ymm0    # [0,4,1,5,2,6,3,7]
    vpermq   $0x5A, %ymm4, %ymm1    # [4,0,5,1,6,2,7,3]
    vpminsq  %ymm1, %ymm0, %ymm2
    vpmaxsq  %ymm1, %ymm0, %ymm3
    vpblendd $0x0F, %ymm2, %ymm3, %ymm4   # mask 0x0F = 00 00 11 11 -> split upper/lower halves

    # Now the first half (lanes 0-3) and second half (lanes 4-7) are sorted individually,
    # but not merged. Need bitonic merge steps:

    # Step 4-6: merge halves (bitonic)
    # CE(0,7), CE(1,6), CE(2,5), CE(3,4) – reversed compare on second half
    vpermq   $0x4E, %ymm4, %ymm1    # [4,5,6,7,0,1,2,3]
    vpminsq  %ymm1, %ymm4, %ymm2
    vpmaxsq  %ymm1, %ymm4, %ymm3
    vpblendd $0xCC, %ymm2, %ymm3, %ymm4   # mask 0xCC = 11 00 11 00

    # Step 7: CE(0,1), CE(2,3), CE(4,5), CE(6,7) again for the two shortened halves
    vpermq   $0x4E, %ymm4, %ymm1
    vpminsq  %ymm1, %ymm4, %ymm2
    vpmaxsq  %ymm1, %ymm4, %ymm3
    vpblendd $0x55, %ymm2, %ymm3, %ymm4

    # Step 8: CE(0,2), CE(1,3), CE(4,6), CE(5,7)
    vpermq   $0xE4, %ymm4, %ymm0
    vpermq   $0x1B, %ymm4, %ymm1
    vpminsq  %ymm1, %ymm0, %ymm2
    vpmaxsq  %ymm1, %ymm0, %ymm3
    vpblendd $0x33, %ymm2, %ymm3, %ymm4

    # Step 9: CE(0,1), CE(2,3), CE(4,5), CE(6,7)
    vpermq   $0x4E, %ymm4, %ymm1
    vpminsq  %ymm1, %ymm4, %ymm2
    vpmaxsq  %ymm1, %ymm4, %ymm3
    vpblendd $0x55, %ymm2, %ymm3, %ymm4

    # ymm4 is now sorted
    vmovdqu  %ymm4, (%rsi)

    addq     $64, %rsi
    decq     %rcx
    jnz      .Lloop

.Lend:
    vzeroupper
    ret
