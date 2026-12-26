# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n = %rdi, a = %rsi, counts = %rdx
#
# Computes popcount of each 64-bit element of a into counts.
# Strategy: per-byte population count via two vpshufb nibble-table
# lookups (low nibble and high nibble of each byte, both masked to
# 4 bits first so no selector byte ever has its MSB set), add the
# per-byte counts (max 8, no carry overflow across bytes), then
# vpsadbw against zero to sum the 8 byte-counts of each 64-bit lane
# into the final 64-bit popcount.
# No AVX-512, no function calls, no POPCNT instruction required.

    .text
    .globl popcount
    .type popcount, @function
    .align 16
popcount:
    # %ymm1: popcount lookup table (duplicated in both 128-bit lanes)
    vmovdqa .Ltab(%rip), %ymm1
    # %ymm2: 0x0F mask, used to isolate the low nibble of each byte
    #        (also guarantees vpshufb selector MSBs are clear)
    vmovdqa .Lmask(%rip), %ymm2
    # %ymm3: zero, used as the second (zero) operand of vpsadbw
    vpxor   %xmm3, %xmm3, %xmm3

.Lloop:
    cmp     $4, %rdi
    jb      .Ltail

    # Process 4 x 64-bit (32 bytes) per iteration
    vmovdqu (%rsi), %ymm0          # ymm0 = a[i..i+3]
    vpand   %ymm2, %ymm0, %ymm4    # low nibbles of every byte
    vpsrlw  $4, %ymm0, %ymm5       # high nibbles shifted down
    vpand   %ymm2, %ymm5, %ymm5    # mask off spill bits from vpsrlw
    vpshufb %ymm1, %ymm4, %ymm4    # popcount of low nibble per byte
    vpshufb %ymm1, %ymm5, %ymm5    # popcount of high nibble per byte
    vpaddb  %ymm5, %ymm4, %ymm4    # per-byte popcount (<= 8)
    vpsadbw %ymm3, %ymm4, %ymm4    # sum 8 bytes per 64-bit lane
    vmovdqu %ymm4, (%rdx)          # store 4 counts
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jmp     .Lloop

.Ltail:
    # Handle remaining 0..3 elements, one 64-bit word at a time
    test    %rdi, %rdi
    jz      .Ldone
    vmovq   (%rsi), %xmm0          # load one 64-bit word
    vpand   %xmm2, %xmm0, %xmm4    # low nibbles
    vpsrlw  $4, %xmm0, %xmm5       # high nibbles shifted down
    vpand   %xmm2, %xmm5, %xmm5    # mask off spill bits from vpsrlw
    vpshufb %xmm1, %xmm4, %xmm4    # popcount of low nibble per byte
    vpshufb %xmm1, %xmm5, %xmm5    # popcount of high nibble per byte
    vpaddb  %xmm5, %xmm4, %xmm4    # per-byte popcount (<= 8)
    vpsadbw %xmm3, %xmm4, %xmm4    # 64-bit popcount in lane 0
    vmovq   %xmm4, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret

    .size popcount, .-popcount

    .section .rodata
    .align 32
.Ltab:
    # popcount of 0..15, duplicated for both 128-bit lanes of the YMM
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 32
.Lmask:
    # 0x0F in every byte, duplicated for both 128-bit lanes
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
