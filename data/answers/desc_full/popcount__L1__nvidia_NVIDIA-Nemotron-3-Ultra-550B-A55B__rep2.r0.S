.section .rodata
.align 32
nibble_popcount:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
mask_0f:
    .fill 32, 1, 0x0F

.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = counts (output array)

    mov %rdi, %rcx            # rcx = n
    shr $2, %rcx              # rcx = n / 4 (vector iterations)
    test %rcx, %rcx
    jz .L_scalar_setup        # Skip vector loop if n < 4

    # Load constants
    vmovdqa nibble_popcount(%rip), %ymm0  # Nibble popcount lookup table (duplicated for 2 lanes)
    vmovdqa mask_0f(%rip), %ymm1          # Mask 0x0F for nibble extraction
    vpxor %ymm2, %ymm2, %ymm2             # Zero register

.L_vector_loop:
    vmovdqu (%rsi), %ymm3                 # Load 4 x u64 (32 bytes)
    add $32, %rsi

    # Extract low nibbles
    vpand %ymm1, %ymm3, %ymm4             # ymm4 = low nibbles

    # Extract high nibbles
    vpsrlq $4, %ymm3, %ymm5               # ymm5 = high nibbles shifted to low position
    vpand %ymm1, %ymm5, %ymm5             # ymm5 = masked high nibbles

    # Lookup popcount for each nibble (per byte)
    vpshufb %ymm0, %ymm4, %ymm4           # ymm4 = popcount(low nibble)
    vpshufb %ymm0, %ymm5, %ymm5           # ymm5 = popcount(high nibble)

    # Sum nibble popcounts -> byte popcounts
    vpaddb %ymm5, %ymm4, %ymm4            # ymm4 = popcount per byte (0-8)

    # Sum byte popcounts into 64-bit words (popcount per u64)
    vpsadbw %ymm2, %ymm4, %ymm4           # ymm4 = 4 x 64-bit popcounts (zero-extended)

    vmovdqu %ymm4, (%rdx)                 # Store 4 x long (32 bytes)
    add $32, %rdx

    dec %rcx
    jnz .L_vector_loop

.L_scalar_setup:
    mov %rdi, %rcx            # rcx = n
    and $3, %rcx              # rcx = n % 4 (remainder)
    jz .L_done

.L_scalar_loop:
    popcnt (%rsi), %r8        # Hardware popcount for single u64
    mov %r8, (%rdx)           # Store result
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .L_scalar_loop

.L_done:
    vzeroupper                # Clean upper YMM state for ABI compliance
    ret

.size popcount, .-popcount
