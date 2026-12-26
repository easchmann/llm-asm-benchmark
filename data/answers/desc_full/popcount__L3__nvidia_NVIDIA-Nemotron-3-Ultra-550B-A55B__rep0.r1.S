.section .rodata
.align 32
.Lmask_0f:
    .rept 32
    .byte 0x0f
    .endr
.Llut:
    .rept 2
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .endr

.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (long)
    # rsi = a (const unsigned long*)
    # rdx = counts (long*)

    mov     %rdi, %rcx            # rcx = n
    shr     $2, %rcx              # rcx = n / 4 (number of vector iterations)
    jz      .Lscalar_entry        # if n < 4, skip vector loop

    # Load constants
    vmovdqa .Lmask_0f(%rip), %ymm4    # ymm4 = 0x0F mask (32 bytes)
    vmovdqa .Llut(%rip), %ymm5        # ymm5 = popcount LUT for 0..15 (repeated for 2 lanes)
    vpxor   %ymm3, %ymm3, %ymm3       # ymm3 = 0 (for vpsadbw)

.Lvec_loop:
    vmovdqu (%rsi), %ymm0             # Load 4 x uint64_t (32 bytes)
    add     $32, %rsi                 # Advance a pointer

    # Compute popcount for low nibbles
    vmovdqa %ymm0, %ymm1              # Copy for high nibble processing
    vpand   %ymm4, %ymm0, %ymm0       # ymm0 = low nibbles (byte & 0x0F)

    # Compute popcount for high nibbles
    vpsrld  $4, %ymm1, %ymm1          # Shift dwords right by 4 -> high nibble moves to low nibble position
    vpand   %ymm4, %ymm1, %ymm1       # ymm1 = high nibbles (mask low 4 bits)

    # Lookup popcounts (4-bit -> 0..4)
    # vpshufb control, data, dest -> dest = shuffle(data, control)
    # control = nibbles (indices 0..15), data = LUT
    vpshufb %ymm0, %ymm5, %ymm0       # ymm0 = popcount(low nibbles)
    vpshufb %ymm1, %ymm5, %ymm1       # ymm1 = popcount(high nibbles)

    # Sum nibble popcounts to get byte popcounts
    vpaddb  %ymm1, %ymm0, %ymm0       # ymm0 = popcount per byte (0..8)

    # Sum bytes into 64-bit words (popcount per uint64_t)
    vpsadbw %ymm3, %ymm0, %ymm0       # ymm0 = 4 x 64-bit counts

    # Store results
    vmovdqu %ymm0, (%rdx)             # Store 4 x long
    add     $32, %rdx                 # Advance counts pointer

    dec     %rcx
    jnz     .Lvec_loop

.Lscalar_entry:
    # Handle remaining 0..3 elements with scalar popcnt
    mov     %rdi, %rcx
    and     $3, %rcx                  # rcx = n % 4
    jz      .Lend

.Lscalar_loop:
    mov     (%rsi), %rax              # Load uint64_t
    popcnt  %rax, %rax                # Hardware popcount
    mov     %rax, (%rdx)              # Store long
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Lend:
    vzeroupper                        # Clean up AVX state
    ret

.size popcount, .-popcount
