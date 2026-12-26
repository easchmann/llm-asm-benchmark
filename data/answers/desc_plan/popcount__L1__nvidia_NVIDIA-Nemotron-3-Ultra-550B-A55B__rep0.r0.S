.section .rodata
.align 32
.Lpopcnt_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.align 32
.Lnibble_mask:
    .fill 32, 1, 0x0F

.section .text
.align 16
.globl popcount
.type popcount, @function
popcount:
    # Load constants
    vmovdqa .Lpopcnt_table(%rip), %ymm4     # popcount table for 0..15 (duplicated)
    vmovdqa .Lnibble_mask(%rip),  %ymm5     # 32 bytes of 0x0F
    vxorps  %ymm6, %ymm6, %ymm6             # zero vector

    # Loop counters
    mov     %rdi, %rcx
    shr     $2, %rcx                        # rcx = n / 4 (vector iterations)
    test    %rcx, %rcx
    jz      .Lremainder

.Lvector_loop:
    # Load 4 x uint64 (32 bytes)
    vmovdqu (%rsi), %ymm0

    # Split each byte into high/low nibbles
    vmovdqa %ymm0, %ymm1
    vpsrlw  $4, %ymm1, %ymm1                # high nibbles -> low bits (per byte)
    vand    %ymm5, %ymm0, %ymm0             # low nibbles
    vand    %ymm5, %ymm1, %ymm1             # high nibbles (masked)

    # Lookup popcount per nibble
    vpshufb %ymm4, %ymm0, %ymm0             # popcount(low nibble)
    vpshufb %ymm4, %ymm1, %ymm1             # popcount(high nibble)

    # Sum nibble counts -> popcount per byte (0..8)
    vpaddb  %ymm1, %ymm0, %ymm0

    # Sum 8 bytes per 64-bit lane -> 4 x 64-bit popcounts
    vpsadbw %ymm6, %ymm0, %ymm0

    # Extract the four 64-bit results and store
    vextracti128 $1, %ymm0, %xmm1           # high 128 bits (results 2,3)
    vpextrq  $0, %xmm0, %rax                # result 0
    movq     %rax, (%rdx)
    vpextrq  $1, %xmm0, %rax                # result 1
    movq     %rax, 8(%rdx)
    vpextrq  $0, %xmm1, %rax                # result 2
    movq     %rax, 16(%rdx)
    vpextrq  $1, %xmm1, %rax                # result 3
    movq     %rax, 24(%rdx)

    # Advance pointers
    addq     $32, %rsi
    addq     $32, %rdx
    dec      %rcx
    jnz      .Lvector_loop

.Lremainder:
    # Handle remaining 0..3 elements with scalar popcnt
    mov     %rdi, %rax
    and     $3, %rax                        # rax = n % 4
    test    %rax, %rax
    jz      .Lend

.Lscalar_loop:
    movq    (%rsi), %r8
    popcnt  %r8, %r8
    movq    %r8, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    dec     %rax
    jnz     .Lscalar_loop

.Lend:
    ret

.size popcount, .-popcount
