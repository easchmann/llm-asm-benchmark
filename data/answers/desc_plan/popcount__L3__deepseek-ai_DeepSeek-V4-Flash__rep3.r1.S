    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    # vector loop processes 4 elements per iteration (256-bit)

    movq    %rdi, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = n / 4  (vector iterations)

    testq   %rcx, %rcx
    jz      .Lscalar_loop       # if n < 4, skip vector

    # Load lookup table for nibble popcounts into ymm2 (duplicated in both 128-bit lanes)
    lea     .Lpopcnt_lut(%rip), %rax
    vmovdqa (%rax), %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   # duplicate table in upper lane

    # Masks for bit-slicing
    # We'll use ymm3 = 0x0F0F0F0F0F0F0F0F (mask low nibble of each byte)
    movq    $0x0F0F0F0F0F0F0F0F, %rax
    vmovq   %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3

.Lvector_loop:
    vmovdqu (%rsi), %ymm0           # load 4 x 64-bit values
    vpsrlq  $4, %ymm0, %ymm1        # shift right 4 bits per 64-bit lane
    vpand   %ymm3, %ymm0, %ymm0     # low nibbles
    vpand   %ymm3, %ymm1, %ymm1     # high nibbles

    vpshufb %ymm0, %ymm2, %ymm0     # popcount low nibbles per byte
    vpshufb %ymm1, %ymm2, %ymm1     # popcount high nibbles per byte
    vpaddb  %ymm1, %ymm0, %ymm0     # add per-byte counts

    vpsadbw %ymm0, %ymm0, %ymm0     # sum bytes within each 64-bit lane -> 64-bit counts

    vmovdqu %ymm0, (%rdx)           # store 4 result counts

    addq    $32, %rsi               # advance a by 4*8 bytes
    addq    $32, %rdx               # advance counts by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_loop:
    # rcx = 0 now; compute remainder = n % 4
    movq    %rdi, %r8
    andq    $3, %r8                 # r8 = n & 3  (remainder)

    testq   %r8, %r8
    jz      .Ldone

.Lscalar_iter:
    movq    (%rsi), %r9             # load one unsigned long
    # standard popcount for 64-bit using SWAR (no popcnt instruction)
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

    movq    %rax, (%rdx)            # store result

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_iter

.Ldone:
    ret

.section .rodata
.align 16
.Lpopcnt_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.Lpopcount_end:
.size popcount, .Lpopcount_end - popcount
