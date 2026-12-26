.section .rodata
.align 32
mask_0f:
    .fill 32, 1, 0x0F
lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
mask_ffff:
    .quad 0x0000FFFF, 0x0000FFFF, 0x0000FFFF, 0x0000FFFF

.section .text
.globl popcount
.type popcount, @function
popcount:
    # Load constants into registers (volatile YMM regs per SysV ABI)
    vmovdqa mask_0f(%rip), %ymm5
    vmovdqa lut(%rip), %ymm4
    vmovdqa mask_ffff(%rip), %ymm6

    # Arguments: n (rdi), a (rsi), counts (rdx)
    mov %rdi, %rcx          # Copy n to rcx for loop counter
    shr $2, %rcx            # rcx = n / 4 (number of vector iterations)
    je .Lscalar             # If n < 4, skip vector loop

.Lvector:
    # Load 4 x uint64 (32 bytes) from a
    vmovdqu (%rsi), %ymm0

    # --- AVX2 Population Count (byte-wise, then horizontal sum) ---
    vmovdqa %ymm0, %ymm1            # Copy for high nibble processing
    vpsrlw $4, %ymm1, %ymm1         # Shift right 4 bits (per 16-bit word) to bring high nibbles to low position
    vpand %ymm5, %ymm0, %ymm0       # Mask low nibbles (0x0F)
    vpand %ymm5, %ymm1, %ymm1       # Mask high nibbles (now in low position)

    # vpshufb operand order (AT&T VEX): indices, table, dest
    vpshufb %ymm0, %ymm4, %ymm0     # Lookup popcount for low nibbles (indices in ymm0, table in ymm4)
    vpshufb %ymm1, %ymm4, %ymm1     # Lookup popcount for high nibbles

    vpaddb %ymm1, %ymm0, %ymm0      # Sum nibble popcounts -> byte popcounts (0..8)

    vpxor %ymm1, %ymm1, %ymm1       # Zero ymm1
    vpsadbw %ymm1, %ymm0, %ymm0     # Sum 8 bytes per 64-bit lane -> 16-bit popcounts in each 64-bit lane

    vpand %ymm6, %ymm0, %ymm0       # Mask to keep low 16 bits of each 64-bit lane (zero extend to 64-bit)

    # Store 4 x int64 (32 bytes) to counts
    vmovdqu %ymm0, (%rdx)

    add $32, %rsi                   # Advance a pointer
    add $32, %rdx                   # Advance counts pointer
    dec %rcx
    jne .Lvector

.Lscalar:
    # Handle remaining 0..3 elements using scalar popcnt
    and $3, %rdi                    # rdi = n % 4
    je .Lend

.Lscalar_loop:
    mov (%rsi), %rax                # Load uint64
    popcnt %rax, %rax               # Hardware popcount
    mov %rax, (%rdx)                # Store result
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jne .Lscalar_loop

.Lend:
    vzeroupper                      # Clean upper YMM state for ABI compliance
    ret

.size popcount, .-popcount
