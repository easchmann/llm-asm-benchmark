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

    # Compute popcount for each 64-bit element using byte-wise lookup with pshufb
    # Step 1: Split each byte into low and high nibbles
    vmovdqa %ymm0, %ymm1
    vpsrlq $4, %ymm1, %ymm1          # Shift each 64-bit right by 4 to get high nibbles in low 4 bits

    # Mask low nibbles (0x0F)
    vmovdqa .Lnibble_mask(%rip), %ymm2
    vpand %ymm2, %ymm0, %ymm0        # ymm0 = low nibbles
    vpand %ymm2, %ymm1, %ymm1        # ymm1 = high nibbles (in low 4 bits)

    # Lookup popcount for each nibble (4-bit) using pshufb with 16-byte table
    vmovdqa .Lpopcnt_table(%rip), %ymm2
    vpshufb %ymm2, %ymm0, %ymm0      # ymm0 = popcount of low nibbles
    vpshufb %ymm2, %ymm1, %ymm1      # ymm1 = popcount of high nibbles
    vpaddb %ymm1, %ymm0, %ymm0       # ymm0 = popcount per byte (0..8)

    # Sum per 64-bit element (8 bytes each) using vpsadbw against zero
    vpxor %ymm1, %ymm1, %ymm1        # zero
    vpsadbw %ymm1, %ymm0, %ymm0      # ymm0: 4 x 16-bit sums in low 16 bits of each 64-bit lane

    # Extract 16-bit sums and zero-extend to 64-bit
    # vpmovzxwq requires source to be 128-bit (4 x 16-bit) -> 256-bit (4 x 64-bit)
    # Our sums are in bits 0-15 of each 64-bit lane of ymm0 (256-bit).
    # Extract low 128 bits (first two 64-bit lanes = first two sums) and high 128 bits (last two sums)
    vextracti128 $0, %ymm0, %xmm0    # xmm0 = low 128 bits (sum0, sum1 in 16-bit lanes)
    vextracti128 $1, %ymm0, %xmm1    # xmm1 = high 128 bits (sum2, sum3 in 16-bit lanes)
    vpmovzxwq %xmm0, %ymm0           # ymm0 = zero-extend 4x16-bit from xmm0 to 4x64-bit
    vpmovzxwq %xmm1, %ymm1           # ymm1 = zero-extend 4x16-bit from xmm1 to 4x64-bit

    # We only need 4 x 64-bit results total. ymm0 has first two, ymm1 has last two.
    # Combine: insert ymm1 low 128 bits into ymm0 high 128 bits
    vinserti128 $1, %xmm1, %ymm0, %ymm0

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
    # Use hardware popcnt instruction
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
    # popcount for 0..15 (repeated 16 times for 256-bit pshufb)
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.Lpopcount_end:
.previous
.section .note.GNU-stack,"",@progbits

.size popcount, .Lpopcount_end - popcount
