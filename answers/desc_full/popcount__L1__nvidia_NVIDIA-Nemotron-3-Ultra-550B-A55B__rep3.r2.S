.section .rodata
.align 32
popcnt_table:
    # 16-byte popcount table for values 0..15, duplicated for 32-byte YMM load
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = counts (output array)

    testq   %rdi, %rdi
    jle     .Lend

    # Vectorized loop: process 4 elements (32 bytes) per iteration
    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = n / 4
    testq   %rcx, %rcx
    jz      .Lremainder

    # Load popcount lookup table into YMM5 (constant for the loop)
    vmovdqa popcnt_table(%rip), %ymm5

.Lvec_loop:
    vmovdqu (%rsi), %ymm0         # Load 4 x uint64_t (32 bytes)
    vpsrlw  $4, %ymm0, %ymm1      # Shift right 4 bits per word to bring high nibbles to low position
    vpshufb %ymm0, %ymm5, %ymm0   # Lookup popcount for low nibbles (ymm0 = table[ymm0 & 0xF])
    vpshufb %ymm1, %ymm5, %ymm1   # Lookup popcount for high nibbles (ymm1 = table[ymm1 & 0xF])
    vpaddb  %ymm1, %ymm0, %ymm0   # Sum low + high nibble popcounts per byte
    vpxor   %ymm1, %ymm1, %ymm1   # Zero ymm1
    vpsadbw %ymm1, %ymm0, %ymm0   # Sum bytes into 4 x uint64_t counts (per 8 bytes)
    vmovdqu %ymm0, (%rdx)         # Store 4 x int64_t counts

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_loop

.Lremainder:
    andq    $3, %rdi              # rdi = n % 4
    jz      .Lend

.Lscalar_loop:
    movq    (%rsi), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    ret
.size popcount, .-popcount
