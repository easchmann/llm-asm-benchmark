.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (long)
    # rsi = a (const unsigned long*)
    # rdx = counts (long*)

    mov     %rdi, %rcx            # Copy n to rcx
    shr     $2, %rcx              # rcx = n / 4 (vector iterations)

    # Load scalar popcount constants (64-bit immediates require movabs)
    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0f0f0f0f0f0f0f0f, %r10
    movabs  $0x0101010101010101, %r11

    jz      .L_scalar_entry       # If n < 4, skip vector loop

    # Load vector constants (32-byte aligned)
    vmovdqa popcnt_lut(%rip), %ymm5   # Nibble popcount lookup table (duplicated for 2 lanes)
    vmovdqa mask_0f(%rip), %ymm4      # Mask 0x0F (duplicated)
    vpxor   %ymm3, %ymm3, %ymm3       # Zero register for vpsadbw

    .p2align 4
.L_vector_loop:
    vmovdqu (%rsi), %ymm0             # Load 4 x 64-bit elements (unaligned)

    # --- Popcount low nibbles ---
    vpand   %ymm4, %ymm0, %ymm1       # Mask low 4 bits of each byte (indices)
    vpshufb %ymm1, %ymm5, %ymm1       # Lookup popcount for low nibbles (indices in ymm1, table in ymm5)

    # --- Popcount high nibbles ---
    vpsrlw  $4, %ymm0, %ymm2          # Shift right 4 bits per word (high nibble -> low nibble)
    vpand   %ymm4, %ymm2, %ymm2       # Mask low 4 bits (indices for high nibbles)
    vpshufb %ymm2, %ymm5, %ymm2       # Lookup popcount for high nibbles

    # --- Combine and horizontal sum ---
    vpaddb  %ymm2, %ymm1, %ymm1       # Sum low + high nibble popcounts -> popcount per byte (0..8)
    vpsadbw %ymm3, %ymm1, %ymm1       # Sum 8 bytes per qword (against zero) -> 4 x 64-bit popcounts

    vmovdqu %ymm1, (%rdx)             # Store 4 x 64-bit counts (unaligned)

    add     $32, %rsi                 # Advance input pointer (4 * 8 bytes)
    add     $32, %rdx                 # Advance output pointer
    dec     %rcx
    jnz     .L_vector_loop

.L_scalar_entry:
    # Handle remainder (n % 4)
    and     $3, %rdi                  # rdi = n % 4
    jz      .L_done

    .p2align 4
.L_scalar_loop:
    mov     (%rsi), %rax              # Load 64-bit element

    # Software popcount (SWAR algorithm for 64-bit)
    # Step 1: x -= (x >> 1) & 0x5555...
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax

    # Step 2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r9, %rcx
    and     %r9, %rax
    add     %rcx, %rax

    # Step 3: x = (x + (x >> 4)) & 0x0f0f...
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r10, %rax

    # Step 4: x = (x * 0x0101...) >> 56
    imul    %r11, %rax
    shr     $56, %rax                 # Result in low byte of rax

    mov     %rax, (%rdx)              # Store count

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .L_scalar_loop

.L_done:
    vzeroupper                        # Clean upper YMM state for SSE compatibility
    ret

.size popcount, .-popcount

.section .rodata
.align 32
popcnt_lut:
    # Popcount for 0..15, duplicated for two 128-bit lanes (vpshufb operates per-lane in AVX2)
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

mask_0f:
    .fill 32, 1, 0x0f                 # 32 bytes of 0x0F
