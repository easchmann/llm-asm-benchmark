.text
.globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    # n >= 1

    # Load constants
    vbroadcasti128 .Lmask_low(%rip), %ymm3    # ymm3 = 0x0F repeated
    vbroadcasti128 .Lpopcnt_table(%rip), %ymm5 # ymm5 = popcount lookup table (0..15)

    vpxor %ymm0, %ymm0, %ymm0                # ymm0 = zero

    # Main loop: process 4 elements per iteration
    movq %rdi, %rcx
    shrq $2, %rcx                            # rcx = n / 4
    jz .Lremainder                           # if n < 4

.Lloop_quad:
    # Load 4 unsigned longs (32 bytes)
    vmovdqu (%rsi), %ymm1

    # Low nibbles: a & 0x0F
    vpand %ymm3, %ymm1, %ymm6

    # High nibbles: (a >> 4) & 0x0F  (per 16-bit word shift then mask)
    vpsrlw $4, %ymm1, %ymm7
    vpand %ymm3, %ymm7, %ymm7

    # Apply popcount table to nibbles
    vpshufb %ymm6, %ymm5, %ymm6   # popcount of low nibbles per byte
    vpshufb %ymm7, %ymm5, %ymm7   # popcount of high nibbles per byte

    # Add the two per byte
    vpaddb %ymm7, %ymm6, %ymm6    # popcount per byte (0..8)

    # Horizontal sum of bytes for each 64-bit element
    vpsadbw %ymm0, %ymm6, %ymm8   # 4 x 64-bit popcounts

    # Store result
    vmovdqu %ymm8, (%rdx)

    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .Lloop_quad

.Lremainder:
    # Handle remaining n % 4 elements scalar
    movq %rdi, %rcx
    andq $3, %rcx
    jz .Ldone

.Lscalar:
    movq (%rsi), %r8
    # SWAR popcount for 64-bit value
    movq %r8, %rax
    shrq $1, %rax
    movabs $0x5555555555555555, %r9
    andq %r9, %rax
    subq %rax, %r8

    movq %r8, %rax
    shrq $2, %rax
    movabs $0x3333333333333333, %r9
    andq %r9, %rax
    andq %r9, %r8
    addq %rax, %r8

    movq %r8, %rax
    shrq $4, %rax
    addq %rax, %r8
    movabs $0x0F0F0F0F0F0F0F0F, %r9
    andq %r9, %r8

    movabs $0x0101010101010101, %r9
    imulq %r9, %r8
    shrq $56, %r8

    movq %r8, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar

.Ldone:
    vzeroupper
    ret

.section .rodata
.align 32
.Lmask_low:
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
.Lpopcnt_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
