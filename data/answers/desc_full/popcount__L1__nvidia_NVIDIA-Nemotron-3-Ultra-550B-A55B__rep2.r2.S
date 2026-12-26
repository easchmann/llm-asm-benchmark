.section .rodata
.align 16
nibble_popcount:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
mask_0f:
    .fill 16, 1, 0x0F

.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = counts (output array)

    mov %rdi, %rcx            # rcx = n
    shr $1, %rcx              # rcx = n / 2 (vector iterations, 2 elements per 128-bit vector)
    test %rcx, %rcx
    jz .L_scalar_setup        # Skip vector loop if n < 2

    # Load constants into XMM registers
    vmovdqa nibble_popcount(%rip), %xmm0  # Nibble popcount lookup table (16 bytes)
    vmovdqa mask_0f(%rip), %xmm1          # Mask 0x0F for nibble extraction (16 bytes)
    vpxor %xmm2, %xmm2, %xmm2             # Zero register

.L_vector_loop:
    vmovdqu (%rsi), %xmm3                 # Load 2 x u64 (16 bytes)
    add $16, %rsi

    # Extract low nibbles
    vpand %xmm1, %xmm3, %xmm4             # xmm4 = low nibbles

    # Extract high nibbles
    vpsrlq $4, %xmm3, %xmm5               # xmm5 = high nibbles shifted to low position
    vpand %xmm1, %xmm5, %xmm5             # xmm5 = masked high nibbles

    # Lookup popcount for each nibble (per byte)
    # Correct operand order: vpshufb indices, table, dest
    vpshufb %xmm4, %xmm0, %xmm4           # xmm4 = popcount(low nibble)
    vpshufb %xmm5, %xmm0, %xmm5           # xmm5 = popcount(high nibble)

    # Sum nibble popcounts -> byte popcounts
    vpaddb %xmm5, %xmm4, %xmm4            # xmm4 = popcount per byte (0-8)

    # Sum byte popcounts into 64-bit words (popcount per u64)
    vpsadbw %xmm2, %xmm4, %xmm4           # xmm4 = 2 x 64-bit popcounts (zero-extended)

    vmovdqu %xmm4, (%rdx)                 # Store 2 x long (16 bytes)
    add $16, %rdx

    dec %rcx
    jnz .L_vector_loop

.L_scalar_setup:
    mov %rdi, %rcx            # rcx = n
    and $1, %rcx              # rcx = n % 2 (remainder)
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
