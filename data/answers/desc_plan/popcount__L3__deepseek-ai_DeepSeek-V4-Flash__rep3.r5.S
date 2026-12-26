    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts

    # Compute vector loop count = n / 4
    movq    %rdi, %rcx
    shrq    $2, %rcx

    testq   %rcx, %rcx
    jz      .Lscalar_setup

    # Load lookup table for nibble popcounts into ymm2 (duplicated in both 128-bit lanes)
    lea     .Lpopcnt_lut(%rip), %rax
    vmovdqa (%rax), %xmm2
    vinserti128 $1, %xmm2, %ymm2, %ymm2

    # Mask for low nibble (0x0F repeated)
    movq    $0x0F0F0F0F0F0F0F0F, %rax
    vmovq   %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3

.Lvector_loop:
    vmovdqu (%rsi), %ymm0               # load 4x64-bit values
    vpsrlq  $4, %ymm0, %ymm1            # shift right 4 bits per 64-bit lane
    vpand   %ymm3, %ymm0, %ymm0         # low nibbles
    vpand   %ymm3, %ymm1, %ymm1         # high nibbles

    vpshufb %ymm0, %ymm2, %ymm0         # popcount low nibbles per byte
    vpshufb %ymm1, %ymm2, %ymm1         # popcount high nibbles per byte
    vpaddb  %ymm1, %ymm0, %ymm0         # add per-byte counts

    vpsadbw %ymm0, %ymm0, %ymm0         # horizontal sum within 64-bit lanes

    vmovdqu %ymm0, (%rdx)               # store 4 results

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_setup:
    # remainder = n & 3
    movq    %rdi, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_iter:
    movq    (%rsi), %r9                 # load one unsigned long
    # 64-bit SWAR popcount algorithm
    movq    %r9, %rax

    # step 1: x = x - ((x >> 1) & 0x5555555555555555)
    movq    %rax, %r10
    shrq    $1, %r10
    movabsq $0x5555555555555555, %r11
    andq    %r11, %r10
    subq    %r10, %rax

    # step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq    %rax, %r10
    shrq    $2, %r10
    movabsq $0x3333333333333333, %r11
    andq    %r11, %rax
    andq    %r11, %r10
    addq    %r10, %rax

    # step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %rax, %r10
    shrq    $4, %r10
    addq    %r10, %rax
    movabsq $0x0F0F0F0F0F0F0F0F, %r11
    andq    %r11, %rax

    # step 4: multiply by 0x0101010101010101 and shift right 56
    movabsq $0x0101010101010101, %r10
    imulq   %r10, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_iter

.Ldone:
    ret

.size popcount, .-popcount

.section .rodata
.align 16
.Lpopcnt_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
