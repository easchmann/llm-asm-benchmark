#include <asm/unistd.h>

.text
.p2align 4
.type popcount, @function
.globl popcount

popcount:
    # RDI = n (number of elements)
    # RSI = a (input array, const unsigned long*)
    # RDX = counts (output array, long*)

    testq %rdi, %rdi
    jle .Ldone

    # Check if n >= 4 for vectorized path
    cmpq $4, %rdi
    jl .Lscalar

    # Vectorized processing for chunks of 4 elements (256-bit YMM registers)
    # We'll process 4 elements per iteration using AVX2

.Lvector_loop:
    # Load 4 x 64-bit elements (256 bits) from a
    vmovdqu (%rsi), %ymm0

    # Compute popcount for each 64-bit element using parallel bit deposit and population count
    # Method: Use vpshufb with lookup table for bytes, then horizontal sum
    # But more efficient: use vpbroadcastq and bitwise operations, or use built-in vpopcnt if available
    # Since AVX2 doesn't have vpopcntq, we use byte-wise lookup with pshufb

    # We'll use the standard byte-popcount with pshufb approach
    # Prepare lookup table for 0-15 popcount (nibble)
    # But we can do 8-bit lookup: 16-entry table for 4-bit, but better: use 256-entry table? No, pshufb only 16 entries.
    # Standard method: split each byte into two nibbles, lookup each, sum.

    # However, we can use the following sequence for 64-bit popcount in vector:
    # vpopcntd/q not in AVX2. We'll use the pshufb method on bytes.

    # We have 4 x 64-bit = 32 bytes in ymm0
    # We'll compute popcount per byte, then sum per qword.

    # Step 1: Duplicate the 32 bytes to process low and high nibbles
    vmovdqa %ymm0, %ymm1
    vpsrlq $4, %ymm1, %ymm1          # Shift each 64-bit right by 4 to get high nibbles in low 4 bits
    vandq .Lnibble_mask(%rip), %ymm0, %ymm0   # Mask low nibbles (0x0F)
    vandq .Lnibble_mask(%rip), %ymm1, %ymm1   # Mask high nibbles (now in low 4 bits)

    # Lookup popcount for each nibble (4-bit) using pshufb with 16-byte table
    # Table: popcount of 0..15
    vmovdqa .Lpopcnt_table(%rip), %ymm2
    vpshufb %ymm0, %ymm2, %ymm0      # ymm0 = popcount of low nibbles
    vpshufb %ymm1, %ymm2, %ymm1      # ymm1 = popcount of high nibbles
    vpaddb %ymm1, %ymm0, %ymm0       # ymm0 = popcount per byte (0..8)

    # Now we have 32 bytes, each with popcount of corresponding byte in original
    # Need to sum per 64-bit element (8 bytes each)
    # Use vpsadbw (sum absolute differences) against zero to get 16-bit sums per 64-bit
    vpxor %ymm1, %ymm1, %ymm1        # zero
    vpsadbw %ymm1, %ymm0, %ymm0      # ymm0 now has 4 x 64-bit popcounts in 16-bit lanes? Wait:
    # vpsadbw computes sum of absolute differences of bytes in 64-bit chunks, producing 16-bit results.
    # It groups 8 bytes -> one 16-bit sum per 64 bits. So for 256-bit, we get 4 x 16-bit sums in low 16 bits of each 64-bit lane.
    # Actually, vpsadbw produces 4 16-bit results in the low 16 bits of each 64-bit lane of the destination.
    # So ymm0 now has: [sum0, 0,0,0,0,0,0, sum1, 0,...] but each sum is 16-bit in bits 0-15 of each 64-bit lane.

    # We need to extract these 16-bit values and store as 64-bit integers.
    # Use vpmovzxwq to zero-extend 16-bit to 64-bit? But vpmovzxwq is AVX2? Yes, vpmovzxwq exists in AVX2.
    # It takes 4 16-bit integers from low 64 bits of source and expands to 4 64-bit integers in 256-bit dest.
    # But our sums are in bits 0-15 of each 64-bit lane. So we can use vpmovzxwq directly on ymm0.
    vpmovzxwq %ymm0, %ymm0           # Expand 4 x 16-bit (in low 16 bits of each 64-bit lane) to 4 x 64-bit in ymm0

    # Store the 4 counts to counts array
    vmovdqu %ymm0, (%rdx)

    # Advance pointers
    addq $32, %rsi        # 4 * 8 = 32 bytes
    addq $32, %rdx
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lvector_loop

    # Process remaining elements (0-3) with scalar
    testq %rdi, %rdi
    je .Ldone

.Lscalar:
    # Scalar loop for remaining 1-3 elements
    # Use hardware popcnt instruction (SSE4.2, but available on all x86-64 with popcnt)
    # We'll use the popcnt instruction in a loop.
    # But we can also do the same v &= v-1 loop, but popcnt is faster.
    # Since we can use SSE2, AVX, AVX2, popcnt is a separate feature. But it's standard on modern CPUs.
    # The problem says we may use SSE2, AVX, AVX2. popcnt is not explicitly forbidden, but it's a scalar instruction.
    # We'll use the scalar popcnt instruction for simplicity and speed.

    # However, to be safe without assuming popcnt, we could use the same bitwise method, but the C code uses v &= v-1.
    # But the function is allowed to use any instructions. popcnt is widely available.
    # We'll use popcnt.

    # But note: the C code uses long for counts, which is 64-bit. popcntq returns 64-bit count.
    # We'll do:
    #   popcnt %rsi, %rcx
    #   mov %rcx, (%rdx)
    #   add $8, %rsi; add $8, %rdx; dec %rdi; jnz

    # Actually, we can just use the popcnt instruction in a loop.

.Lscalar_loop:
    movq (%rsi), %rax
    popcnt %rax, %rcx
    movq %rcx, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lscalar_loop

.Ldone:
    ret

# Data section
.section .rodata
.p2align 4
.Lnibble_mask:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F

.Lpopcnt_table:
    # popcount for 0..15
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.size popcount, .-popcount
