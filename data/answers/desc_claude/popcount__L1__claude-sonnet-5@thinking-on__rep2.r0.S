# void popcount(long n, const unsigned long *a, long *counts)
#
# For each i in [0, n), counts[i] = popcount(a[i]).
# Vectorized with AVX2 using the classic nibble lookup-table technique
# combined with VPSADBW to sum bytes within each 64-bit lane.
# Remainder elements (n % 4) are handled with a scalar SWAR bit trick.

.section .rodata
.align 32
lookup_tbl:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
lowmask_val:
    .byte 0x0f

.section .text
.globl popcount
.type popcount,@function
popcount:
    # ymm6 = nibble popcount lookup table (two 16-byte copies)
    vmovdqa lookup_tbl(%rip), %ymm6
    # ymm0 = all zeros (used by VPSADBW)
    vpxor   %ymm0, %ymm0, %ymm0
    # ymm1 = 0x0f broadcast to every byte
    vpbroadcastb lowmask_val(%rip), %ymm1

    movq    %rdi, %rax        # rax = n
    xorq    %rcx, %rcx        # rcx = i = 0
    movq    %rax, %r9
    andq    $-4, %r9          # r9 = n rounded down to a multiple of 4

.Lvec_loop:
    cmpq    %r9, %rcx
    jge     .Lscalar_loop
    vmovdqu (%rsi,%rcx,8), %ymm2      # load 4 x 64-bit values

    vpsrlw  $4, %ymm2, %ymm4          # ymm4 = v >> 4 (per 16-bit word)
    vpand   %ymm1, %ymm2, %ymm3       # ymm3 = low nibbles
    vpand   %ymm1, %ymm4, %ymm4       # ymm4 = high nibbles

    vpshufb %ymm3, %ymm6, %ymm5       # ymm5 = popcount(low nibbles)
    vpshufb %ymm4, %ymm6, %ymm7       # ymm7 = popcount(high nibbles)
    vpaddb  %ymm7, %ymm5, %ymm5       # ymm5 = per-byte popcount of v

    # Sum the 8 bytes within each 64-bit lane: result fits in low 16
    # bits of each 64-bit lane, upper bits are zero.
    vpsadbw %ymm0, %ymm5, %ymm5

    vmovdqu %ymm5, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lscalar_loop:
    cmpq    %rax, %rcx
    jge     .Ldone
    movq    (%rsi,%rcx,8), %r9

    movq    %r9, %r10
    shrq    $1, %r10
    movabsq $0x5555555555555555, %r11
    andq    %r11, %r10
    subq    %r10, %r9

    movq    %r9, %r10
    shrq    $2, %r10
    movabsq $0x3333333333333333, %r11
    andq    %r11, %r9
    andq    %r11, %r10
    addq    %r10, %r9

    movq    %r9, %r10
    shrq    $4, %r10
    addq    %r10, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
    andq    %r11, %r9

    movabsq $0x0101010101010101, %r11
    imulq   %r11, %r9
    shrq    $56, %r9

    movq    %r9, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size popcount, .-popcount
