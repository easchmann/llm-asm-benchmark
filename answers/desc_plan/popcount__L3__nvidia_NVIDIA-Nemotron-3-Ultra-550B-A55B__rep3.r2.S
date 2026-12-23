.section .rodata
.align 32
table_4bit:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.align 32
mask_low_nibble:
    .fill 32, 1, 0x0F

.section .text
.p2align 4
.globl popcount
.type popcount, @function
popcount:
    # Load vector constants (AVX2)
    vmovdqu table_4bit(%rip), %xmm1        # Load 16-byte table into low lane
    vinserti128 $1, %xmm1, %ymm1, %ymm1    # Duplicate to high lane
    vmovdqu mask_low_nibble(%rip), %ymm5   # 0x0F mask for nibble extraction
    vxorpd %ymm4, %ymm4, %ymm4             # Zero vector for vpsadbw

    # Load scalar constants for tail loop (64-bit immediates require registers)
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

    # Vector loop: process 4 elements (32 bytes) per iteration
.Lvector_loop:
    cmp $4, %rdi
    jl .Ltail_loop

    vmovdqu (%rsi), %ymm0                    # Load 4 x unsigned long

    # Parallel popcount for 4x64-bit using 4-bit lookup + PSADBW
    vpand %ymm5, %ymm0, %ymm2                # Low nibbles
    vpsrlw $4, %ymm0, %ymm3                  # Shift high nibbles down (per 16-bit word)
    vpand %ymm5, %ymm3, %ymm3                # Mask high nibbles
    vpshufb %ymm1, %ymm2, %ymm2              # Lookup popcount for low nibbles
    vpshufb %ymm1, %ymm3, %ymm3              # Lookup popcount for high nibbles
    vpaddb %ymm3, %ymm2, %ymm0               # Sum nibble counts -> byte popcounts (0-8)
    vpsadbw %ymm4, %ymm0, %ymm0              # Horizontal sum per 64-bit lane

    vmovdqu %ymm0, (%rdx)                    # Store 4 x long counts

    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    jmp .Lvector_loop

# Scalar tail loop: process remaining 1-3 elements
.Ltail_loop:
    test %rdi, %rdi
    jz .Ldone

    mov (%rsi), %rax                         # Load element

    # SWAR population count (64-bit)
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    mov %rax, %rcx
    shr $4, %rcx
    add %rax, %rcx
    and %r10, %rcx
    imul %r11, %rcx
    shr $56, %rcx

    mov %rcx, (%rdx)                         # Store count

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jmp .Ltail_loop

.Ldone:
    vzeroupper
    ret
.size popcount, .-popcount
