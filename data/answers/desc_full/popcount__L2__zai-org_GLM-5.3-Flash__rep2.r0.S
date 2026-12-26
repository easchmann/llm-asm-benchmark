# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n = %rdi, a = %rsi, counts = %rdx
#
# Computes popcount of each 64-bit element of a into counts.
# Strategy: for each vector of data, compute a per-byte population
# count using two vpshufb nibble-table lookups (the low nibble and
# the high nibble of each byte), add the bytes together (max 8 per
# byte, no overflow), then use vpsadbw against zero to sum the 8
# byte-popcounts of each 64-bit lane into the final 64-bit popcount.
# No AVX-512, no function calls, POPCNT instruction not required.

    .text
    .globl popcount
    .type popcount, @function
    .align 16
popcount:
    # %ymm1: popcount table (duplicated in both 128-bit lanes)
    vmovdqa .Ltab(%rip), %ymm1
    # %ymm6: zero, used as the second (zero) operand of vpsadbw
    vpxor   %xmm6, %xmm6, %xmm6

.Lloop:
    cmp     $4, %rdi
    jb      .Ltail

    # Process 4 x 64-bit (32 bytes) per iteration
    vmovdqu (%rsi), %ymm0          # ymm0 = a[i..i+3]
    vpsrlw  $4, %ymm0, %ymm3       # high nibbles shifted down
                                   # (vpshufb masks index to 4 bits)
    vpshufb %ymm1, %ymm0, %ymm4    # popcount of low nibble of each byte
    vpshufb %ymm1, %ymm3, %ymm3    # popcount of high nibble of each byte
    vpaddb  %ymm3, %ymm4, %ymm4    # per-byte popcount (<= 8)
    vpsadbw %ymm6, %ymm4, %ymm4    # sum 8 bytes per 64-bit lane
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
    vpsrlw  $4, %xmm0, %xmm3
    vpshufb %xmm1, %xmm0, %xmm4    # low nibbles
    vpshufb %xmm1, %xmm3, %xmm3    # high nibbles
    vpaddb  %xmm3, %xmm4, %xmm4
    vpsadbw %xmm6, %xmm4, %xmm4    # 64-bit popcount in lane 0
    vmovq   %xmm4, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
.Ltab:
    # popcount of 0..15, duplicated for both 128-bit lanes of the YMM
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .size popcount, .-popcount
