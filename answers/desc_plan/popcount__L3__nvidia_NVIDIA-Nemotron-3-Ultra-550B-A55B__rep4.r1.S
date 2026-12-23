.section .rodata
.align 32
nibble_popcount:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
mask_low:
    .fill 32, 1, 0x0F

.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n, RSI = a, RDX = counts
    # Compute vector loop count (n/4) and remainder (n%4)
    mov %rdi, %rcx
    shr $2, %rcx            # RCX = n / 4
    mov %rdi, %r8
    and $3, %r8             # R8 = n % 4

    # Load constants into vector registers
    vmovdqu nibble_popcount(%rip), %ymm4
    vmovdqu mask_low(%rip), %ymm5
    vpxor %ymm6, %ymm6, %ymm6   # YMM6 = 0

    test %rcx, %rcx
    jz 1f                     # Skip vector loop if n < 4

    .p2align 4
vector_loop:
    vmovdqu (%rsi), %ymm0             # Load 4 x unsigned long (32 bytes)

    # Low nibble popcount
    vpand %ymm5, %ymm0, %ymm1         # YMM1 = YMM0 & 0x0F (low nibbles)
    vpshufb %ymm1, %ymm4, %ymm1       # YMM1 = popcount(YMM1) via lookup (control=ymm1, data=ymm4)

    # High nibble popcount
    vpsrlw $4, %ymm0, %ymm2           # YMM2 = YMM0 >> 4 (per 16-bit word)
    vpand %ymm5, %ymm2, %ymm2         # YMM2 = YMM2 & 0x0F (high nibbles -> low)
    vpshufb %ymm2, %ymm4, %ymm2       # YMM2 = popcount(YMM2) via lookup (control=ymm2, data=ymm4)

    # Combine byte popcounts
    vpaddb %ymm2, %ymm1, %ymm1        # YMM1 = byte popcounts of original bytes

    # Horizontal sum: 8 bytes per 64-bit lane -> 4 x 64-bit counts
    vpsadbw %ymm6, %ymm1, %ymm1       # Sum bytes in each 64-bit lane

    vmovdqu %ymm1, (%rdx)             # Store 4 x long (32 bytes)

    add $32, %rsi                     # Advance input pointer
    add $32, %rdx                     # Advance output pointer
    dec %rcx
    jnz vector_loop

1:  # Scalar remainder loop (processes 1 element per iteration)
    test %r8, %r8
    jz done

    .p2align 4
scalar_loop:
    mov (%rsi), %rax
    popcnt %rax, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %r8
    jnz scalar_loop

done:
    ret
.size popcount, .-popcount
