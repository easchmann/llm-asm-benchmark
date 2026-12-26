.section .rodata
.align 32
popcnt_lut_4bit:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
mask_low_nibble:
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
mask_high_nibble:
    .byte 0xF0,0xF0,0xF0,0xF0,0xF0,0xF0,0xF0,0xF0
    .byte 0xF0,0xF0,0xF0,0xF0,0xF0,0xF0,0xF0,0xF0
    .byte 0xF0,0xF0,0xF0,0xF0,0xF0,0xF0,0xF0,0xF0
    .byte 0xF0,0xF0,0xF0,0xF0,0xF0,0xF0,0xF0,0xF0

.section .text
.global popcount
.type popcount, @function
popcount:
    # RDI = n, RSI = a, RDX = counts
    mov     %rdi, %rcx            # rcx = n
    test    %rcx, %rcx
    jz      .Lend                 # n == 0 (though spec says n >= 1)
    cmp     $4, %rcx
    jl      .Lscalar_loop         # n < 4, use scalar loop

    # Load constants into YMM registers
    vmovdqa popcnt_lut_4bit(%rip), %ymm10
    vmovdqa mask_low_nibble(%rip), %ymm11
    vmovdqa mask_high_nibble(%rip), %ymm12
    vpxor   %ymm13, %ymm13, %ymm13    # zero vector

    # Vector loop: process 4 elements per iteration
    mov     %rcx, %rax
    shr     $2, %rax                # rax = n / 4

.Lvector_loop:
    vmovdqu (%rsi), %ymm0           # load 4x64-bit from a

    # Low nibbles
    vpand   %ymm11, %ymm0, %ymm1    # ymm1 = ymm0 & mask_low
    vpshufb %ymm1, %ymm10, %ymm1    # ymm1 = popcount(low nibble)

    # High nibbles
    vpand   %ymm12, %ymm0, %ymm2    # ymm2 = ymm0 & mask_high
    vpsrlw  $4, %ymm2, %ymm2        # shift right 4 per word
    vpshufb %ymm2, %ymm10, %ymm2    # ymm2 = popcount(high nibble)

    # Sum nibble counts to get byte popcounts
    vpaddb  %ymm2, %ymm1, %ymm1     # ymm1 = popcount per byte (0..8)

    # Sum bytes within each 64-bit word
    vpsadbw %ymm13, %ymm1, %ymm1    # ymm1 = four 64-bit popcounts

    # Store results
    vmovdqu %ymm1, (%rdx)           # store 4x64-bit to counts

    # Advance pointers
    add     $32, %rsi
    add     $32, %rdx
    dec     %rax
    jnz     .Lvector_loop

    # Handle remaining 1-3 elements
    and     $3, %rcx                # rcx = n % 4
    test    %rcx, %rcx
    jz      .Lend

.Lscalar_loop:
    mov     (%rsi), %rax            # load value
    mov     %rax, %r8               # copy for popcnt
    xor     %r9, %r9                # counter
.Lpopcnt_scalar:
    test    %r8, %r8
    jz      .Lstore_scalar
    lea     -1(%r8), %r8            # r8 = r8 - 1
    and     %rax, %r8               # r8 = r8 & rax
    mov     %r8, %rax               # update rax for next iteration
    inc     %r9
    jmp     .Lpopcnt_scalar
.Lstore_scalar:
    mov     %r9, (%rdx)             # store count
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size popcount, .-popcount
