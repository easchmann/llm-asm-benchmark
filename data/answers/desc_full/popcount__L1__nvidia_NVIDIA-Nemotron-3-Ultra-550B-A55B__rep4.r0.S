.section .rodata
.align 32
# Popcount lookup table for 4-bit values (0-15), duplicated for both 128-bit lanes
popcount_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

# Mask for low 4 bits (0x0F), 32 bytes
nibble_mask:
    .fill 32, 1, 0x0F

.section .text
.globl popcount
.type popcount, @function
popcount:
    # Arguments:
    # %rdi = n (long)
    # %rsi = a (const unsigned long *)
    # %rdx = counts (long *)

    testq   %rdi, %rdi
    jz      .Lend

    # Load constants
    vmovdqa popcount_lut(%rip), %ymm4   # LUT for nibble popcount (broadcasted via duplication)
    vmovdqa nibble_mask(%rip), %ymm5    # Mask 0x0F

    # Vectorized loop: process 4 elements (32 bytes) per iteration
    movq    %rdi, %rax
    shrq    $2, %rax                    # rax = n / 4
    testq   %rax, %rax
    jz      .Lscalar

.Lvec_loop:
    # Load 4 x uint64_t (32 bytes)
    vmovdqu (%rsi), %ymm0

    # Split into high/low nibbles
    vpsrlq  $4, %ymm0, %ymm1            # ymm1 = high nibbles
    vpand   %ymm5, %ymm0, %ymm0         # ymm0 = low nibbles
    vpand   %ymm5, %ymm1, %ymm1         # ymm1 = high nibbles (masked)

    # Lookup popcount for each nibble (per byte)
    vpshufb %ymm0, %ymm4, %ymm0         # ymm0 = popcount(low nibbles)
    vpshufb %ymm1, %ymm4, %ymm1         # ymm1 = popcount(high nibbles)

    # Sum nibble counts to get byte counts
    vpaddb  %ymm1, %ymm0, %ymm0         # ymm0 = popcount per byte

    # Horizontal sum of bytes (8 bytes -> 64-bit sum) using PSADBW against zero
    vpxor   %ymm1, %ymm1, %ymm1         # ymm1 = 0
    vpsadbw %ymm0, %ymm1, %ymm0         # ymm0 = 4 x 64-bit popcounts

    # Store 4 x long (32 bytes)
    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .Lvec_loop

# Scalar remainder loop (handles n % 4 elements)
.Lscalar:
    andq    $3, %rdi                    # rdi = n % 4
    jz      .Lend

.Lscalar_loop:
    popcnt  (%rsi), %rcx                # Hardware popcnt for 64-bit
    movq    %rcx, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size popcount, .-popcount
