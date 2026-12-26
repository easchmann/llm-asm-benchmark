.section .rodata
.align 32
.LC_mask_low:
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

.LC_mask_high:
    .byte 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0
    .byte 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0
    .byte 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0
    .byte 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0

.LC_nibble_popcnt:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.LC_permd_control:
    .long 0, 2, 4, 6, 0, 0, 0, 0

.section .text
.globl popcount
.type popcount, @function
popcount:
    mov     %rdi, %rcx                # n -> loop counter

    # Load constants
    vmovdqa .LC_mask_low(%rip), %ymm6     # mask_low  (0x0F)
    vmovdqa .LC_mask_high(%rip), %ymm7    # mask_high (0xF0)
    vmovdqa .LC_nibble_popcnt(%rip), %ymm8 # nibble popcount table
    vmovdqa .LC_permd_control(%rip), %ymm9 # permute control

    cmp     $4, %rcx
    jl      .Lscalar_loop

.Lvector_loop:
    vmovdqu (%rsi), %ymm0           # load 4× unsigned long (32 bytes)

    vpand   %ymm6, %ymm0, %ymm1     # low nibbles
    vpand   %ymm7, %ymm0, %ymm2     # high nibbles
    vpsrlw  $4, %ymm2, %ymm2        # shift high nibbles to low position

    vpshufb %ymm8, %ymm1, %ymm3     # popcount of low nibbles
    vpshufb %ymm8, %ymm2, %ymm4     # popcount of high nibbles
    vpaddb  %ymm4, %ymm3, %ymm3     # popcount per byte (0..8)

    vpxor   %ymm4, %ymm4, %ymm4     # zero
    vpsadbw %ymm4, %ymm3, %ymm3     # sum bytes in each 64-bit lane → four 16-bit sums

    vpermd  %ymm9, %ymm3, %ymm0     # gather the four 32-bit words containing the sums
    vpmovzxwq %xmm0, %ymm0          # zero-extend four 16-bit sums to four 64-bit integers

    vmovdqu %ymm0, (%rdx)           # store 4× long

    add     $32, %rsi               # advance input pointer
    add     $32, %rdx               # advance output pointer
    sub     $4, %rcx                # decrement counter
    cmp     $4, %rcx
    jge     .Lvector_loop

.Lscalar_loop:
    test    %rcx, %rcx
    jz      .Ldone

    popcnt  (%rsi), %rax            # scalar popcnt for remainder
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.size popcount, .-popcount
