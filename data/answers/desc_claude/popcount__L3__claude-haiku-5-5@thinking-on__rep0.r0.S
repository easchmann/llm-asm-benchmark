# popcount(long n, const unsigned long *a, long *counts)
# System V AMD64 ABI: rdi = n, rsi = a, rdx = counts
#
# Uses AVX2 (vpshufb nibble lookup + vpsadbw) for groups of 4 elements,
# and a scalar SWAR fallback for the tail. The POPCNT instruction is not used,
# since it is outside the allowed instruction sets.

        .section .rodata
        .align 32
lut:    # popcount of each nibble 0..15, repeated for both 128-bit lanes
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .align 32
nibmask:
        .rept 32
        .byte 0x0f
        .endr

        .text
        .globl popcount
        .type  popcount, @function
popcount:
        # r8 = n rounded down to a multiple of 4 (vector part)
        mov     %rdi, %r8
        and     $-4, %r8
        xor     %ecx, %ecx              # i = 0
        test    %r8, %r8
        jz      2f

        vbroadcasti128 lut(%rip), %ymm15  # ymm15 = nibble lookup table
        vmovdqa nibmask(%rip), %ymm14     # ymm14 = 0x0f per byte
        vpxor   %xmm13, %xmm13, %xmm13    # ymm13 = 0 (for vpsadbw)

1:      # process elements i..i+3
        vmovdqu (%rsi,%rcx,8), %ymm0      # 4 x 64-bit inputs
        vpsrlw  $4, %ymm0, %ymm1          # high nibbles shifted down
        vpand   %ymm14, %ymm0, %ymm0      # low nibbles
        vpand   %ymm14, %ymm1, %ymm1      # high nibbles
        vpshufb %ymm0, %ymm15, %ymm0      # per-byte popcount of low nibble
        vpshufb %ymm1, %ymm15, %ymm1      # per-byte popcount of high nibble
        vpaddb  %ymm1, %ymm0, %ymm0       # per-byte popcount (0..8)
        vpsadbw %ymm13, %ymm0, %ymm0      # sum bytes in each 64-bit lane
        vmovdqu %ymm0, (%rdx,%rcx,8)      # store 4 x 64-bit counts
        add     $4, %rcx
        cmp     %r8, %rcx
        jb      1b

        vzeroupper

2:      # scalar tail: i .. n-1 using SWAR popcount
        cmp     %rdi, %rcx
        jae     4f
3:
        mov     (%rsi,%rcx,8), %rax       # x
        # x = x - ((x >> 1) & 0x5555...)
        mov     %rax, %r8
        shr     $1, %r8
        movabs  $0x5555555555555555, %r9
        and     %r9, %r8
        sub     %r8, %rax
        # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
        movabs  $0x3333333333333333, %r9
        mov     %rax, %r8
        and     %r9, %rax
        shr     $2, %r8
        and     %r9, %r8
        add     %r8, %rax
        # x = (x + (x >> 4)) & 0x0f0f...
        mov     %rax, %r8
        shr     $4, %r8
        add     %r8, %rax
        movabs  $0x0f0f0f0f0f0f0f0f, %r9
        and     %r9, %rax
        # byte sum via multiplication
        movabs  $0x0101010101010101, %r9
        imul    %r9, %rax
        shr     $56, %rax
        mov     %rax, (%rdx,%rcx,8)
        inc     %rcx
        cmp     %rdi, %rcx
        jb      3b
4:
        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
