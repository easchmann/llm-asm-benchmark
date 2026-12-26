.section .rodata
.align 32
# Lookup table for popcount of 4-bit values (0..15), duplicated for 256-bit vpshufb lanes
lut_nibble:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

# Mask to isolate low nibble (0x0F) - 32 bytes
mask_0f:
    .fill 32, 1, 0x0f

# Zero vector for vpsadbw - 32 bytes
vec_zero:
    .fill 32, 1, 0x00

.align 8
# Constants for scalar SWAR popcount fallback
c_55: .quad 0x5555555555555555
c_33: .quad 0x3333333333333333
c_0f: .quad 0x0F0F0F0F0F0F0F0F
c_01: .quad 0x0101010101010101

.text
.globl popcount
.type popcount, @function
popcount:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = a (const unsigned long*)
    # rdx = counts (long*)

    # Save callee-saved register r12 (used to hold counts pointer)
    push    %r12
    mov     %rdx, %r12            # r12 = counts

    # Load vector constants into YMM registers (caller-saved)
    vmovdqa mask_0f(%rip), %ymm3      # 0x0F mask
    vmovdqa lut_nibble(%rip), %ymm4   # 4-bit popcount LUT
    vpxor   %ymm5, %ymm5, %ymm5       # zero vector

    # Check if we have at least 4 elements for vector loop
    cmp     $4, %rdi
    jl      .L_scalar_entry

.L_vector_loop:
    # Load 4 x unsigned long (32 bytes)
    vmovdqu (%rsi), %ymm0

    # --- Popcount per byte using 4-bit LUT ---
    # Low nibbles
    vpand   %ymm3, %ymm0, %ymm1       # ymm1 = v & 0x0F
    # High nibbles: shift right 4 bits per byte, then mask
    vpsrlb  $4, %ymm0, %ymm2          # ymm2 = v >> 4 (per byte)
    vpand   %ymm3, %ymm2, %ymm2       # ymm2 = (v >> 4) & 0x0F

    # Lookup popcount for each nibble (vpshufb operates per 128-bit lane)
    vpshufb %ymm4, %ymm1, %ymm1       # ymm1 = popcount(low nibbles)
    vpshufb %ymm4, %ymm2, %ymm2       # ymm2 = popcount(high nibbles)

    # Sum low + high nibble popcounts -> popcount per byte (0..8)
    vpaddb  %ymm2, %ymm1, %ymm0       # ymm0 = byte popcounts

    # Horizontal sum of 8 bytes per qword -> 4 x 64-bit popcounts
    vpsadbw %ymm5, %ymm0, %ymm0       # ymm0 = 4 x 64-bit results

    # Store results
    vmovdqu %ymm0, (%r12)

    # Advance pointers and counter
    add     $32, %rsi
    add     $32, %r12
    sub     $4, %rdi
    cmp     $4, %rdi
    jge     .L_vector_loop

.L_scalar_entry:
    # Handle remainder (0..3 elements)
    test    %rdi, %rdi
    jz      .L_done

    # Load scalar constants
    mov     c_55(%rip), %r8
    mov     c_33(%rip), %r9
    mov     c_0f(%rip), %r10
    mov     c_01(%rip), %r11
    mov     %rdi, %rcx                # rcx = remainder count

.L_scalar_loop:
    mov     (%rsi), %rax              # Load value

    # SWAR Popcount (64-bit)
    mov     %rax, %rdx
    shr     %rdx
    and     %r8, %rdx
    sub     %rdx, %rax

    mov     %rax, %rdx
    shr     $2, %rdx
    and     %r9, %rdx
    and     %r9, %rax
    add     %rdx, %rax

    mov     %rax, %rdx
    shr     $4, %rdx
    add     %rdx, %rax
    and     %r10, %rax

    imul    %r11, %rax
    shr     $56, %rax                 # Result in %rax

    mov     %rax, (%r12)              # Store count

    add     $8, %rsi
    add     $8, %r12
    dec     %rcx
    jnz     .L_scalar_loop

.L_done:
    vzeroupper                        # Clean upper YMM state for caller
    pop     %r12
    ret

.size popcount, .-popcount
