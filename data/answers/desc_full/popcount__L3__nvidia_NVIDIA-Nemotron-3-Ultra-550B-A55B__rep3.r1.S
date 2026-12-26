.section .rodata
.align 32
# Lookup table for 4-bit popcount (0..15), duplicated for YMM lanes
popcnt_lut:
    .rept 2
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .endr

# Mask 0x0F for nibble extraction, 32 bytes
mask_0f_32:
    .rept 32
    .byte 0x0f
    .endr

.align 8
# Scalar popcount constants
m1:     .quad 0x5555555555555555
m2:     .quad 0x3333333333333333
m4:     .quad 0x0F0F0F0F0F0F0F0F
m_mul:  .quad 0x0101010101010101

.section .text
.globl popcount
.type popcount, @function
popcount:
    # Arguments:
    # %rdi = n (long)
    # %rsi = a (const unsigned long *)
    # %rdx = counts (long *)

    testq   %rdi, %rdi
    jle     .Lend

    # Load vector constants
    vmovdqa popcnt_lut(%rip), %ymm0      # 4-bit popcount LUT (data source for vpshufb)
    vmovdqa mask_0f_32(%rip), %ymm1      # 0x0F mask
    vxorps  %ymm2, %ymm2, %ymm2          # Zero register for vpsadbw

    # Main vector loop: process 4 elements (32 bytes) per iteration
    movq    %rdi, %rcx
    shrq    $2, %rcx                     # %rcx = n / 4
    testq   %rcx, %rcx
    jz      .Ltail

.Lloop4:
    vmovdqu (%rsi), %ymm3                # Load 4 x uint64_t
    addq    $32, %rsi

    # Low nibbles
    vpand   %ymm1, %ymm3, %ymm4          # %ymm4 = data & 0x0F (indices)
    vpshufb %ymm4, %ymm0, %ymm4          # %ymm4 = popcount(low nibbles) -- mask in src1, data in src2

    # High nibbles
    vpsrlw  $4, %ymm3, %ymm5             # Shift right 4 bits per word
    vpand   %ymm1, %ymm5, %ymm5          # %ymm5 = (data >> 4) & 0x0F (indices)
    vpshufb %ymm5, %ymm0, %ymm5          # %ymm5 = popcount(high nibbles)

    # Sum nibbles -> popcount per byte (0..8)
    vpaddb  %ymm5, %ymm4, %ymm4

    # Horizontal sum of 8 bytes per 64-bit word -> 4 x 64-bit counts (16-bit sums zero-extended)
    vpsadbw %ymm2, %ymm4, %ymm4          # Sum bytes against zero

    # Store results
    vmovdqu %ymm4, (%rdx)
    addq    $32, %rdx

    decq    %rcx
    jnz     .Lloop4

.Ltail:
    # Process remaining 0..3 elements scalar
    andq    $3, %rdi
    jz      .Lend

    # Load scalar constants
    movq    m1(%rip), %r8
    movq    m2(%rip), %r9
    movq    m4(%rip), %r10
    movq    m_mul(%rip), %r11

.Lscalar_loop:
    movq    (%rsi), %rax                 # Load element
    addq    $8, %rsi

    # SWAR popcount for 64-bit
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rax
    andq    %r9, %rcx
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    imulq   %r11, %rax                   # Multiply by 0x0101...
    shrq    $56, %rax                    # Extract sum

    movq    %rax, (%rdx)                 # Store count
    addq    $8, %rdx

    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    vzeroupper
    ret
.size popcount, .-popcount
