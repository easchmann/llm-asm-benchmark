# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: rdi = n, rsi = a, rdx = counts
#
# Strategy:
#   - Main loop (AVX2): 4 elements (32 bytes) per iteration.
#     Per-byte popcount via vpshufb nibble lookups, then horizontal
#     summation per 8-byte group with vpmaddubsw / vpmaddwd / vphaddd,
#     repack to qwords with vpermd + vpmovsxdq.
#   - Tail (1..3 elements): scalar SWAR popcount.
# No calls, no AVX-512.

    .text
    .globl popcount
    .type  popcount, @function
    .align 16
popcount:
    mov     %rdi, %rcx                    # rcx = remaining element count

    vmovdqa .Llut(%rip),   %ymm4          # nibble popcount LUT (both lanes)
    vmovdqa .Lm0f(%rip),   %ymm5          # per-byte mask 0x0F
    vmovdqa .Lonesb(%rip), %ymm6          # bytes of 1 (vpmaddubsw multiplier)
    vmovdqa .Lonesw(%rip), %ymm7          # words of 1 (vpmaddwd multiplier)
    vmovdqa .Lperm(%rip),  %ymm8          # dword permute control {0,1,4,5,0,1,4,5}

.Lvector_loop:
    cmp     $4, %rcx
    jl      .Ltail

    vmovdqu (%rsi), %ymm0                 # 4 x unsigned long

    # per-byte popcount via nibble lookup
    vpand   %ymm5, %ymm0, %ymm1           # low nibble of each byte
    vpsrlw  $4, %ymm0, %ymm2              # shift so high nibbles move into low nibble slots
    vpand   %ymm5, %ymm2, %ymm2           # high nibble of each byte
    vpshufb %ymm1, %ymm4, %ymm1           # popcount(low nibble)
    vpshufb %ymm2, %ymm4, %ymm2           # popcount(high nibble)
    vpaddb  %ymm2, %ymm1, %ymm1           # per-byte bit counts (max 8, no overflow)

    # horizontal sums: bytes -> words (4 bytes) -> dwords (8 bytes = per qword counts)
    vpmaddubsw %ymm6, %ymm1, %ymm1        # word k = count(2k) + count(2k+1)   (<= 16)
    vpmaddwd   %ymm7, %ymm1, %ymm1        # dword m = word(2m) + word(2m+1)    (<= 64)
                                          #   qword j count = dword(2j) + dword(2j+1)

    vphaddd    %ymm1, %ymm1, %ymm1        # lane0: dw0 = q0 count, dw1 = q1 count
                                          # lane1: dw4 = q2 count, dw5 = q3 count
                                          # (dw2,dw3,dw6,dw7 are repeats)
    vpermd     %ymm1, %ymm8, %ymm3        # dw0..dw3 = counts of qword0..qword3
    vpmovsxdq  %xmm3, %ymm3               # sign-extend dwords to longs
    vmovdqu    %ymm3, (%rdx)

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Lvector_loop

.Ltail:
    test    %rcx, %rcx
    jz      .Ldone
    # scalar SWAR popcount of one 64-bit element
    mov     (%rsi), %rax
    mov     %rax, %r8
    shr     $1, %r8
    movabsq $0x5555555555555555, %r9
    and     %r9, %r8
    sub     %r8, %rax                     # x = x - ((x>>1)&0x55..)
    mov     %rax, %r8
    shr     $2, %r8
    movabsq $0x3333333333333333, %r9
    and     %r9, %r8
    and     %r9, %rax
    add     %r8, %rax                     # x = (x&0x33..) + ((x>>2)&0x33..)
    mov     %rax, %r8
    shr     $4, %r8
    add     %r8, %rax                     # x = x + (x>>4)
    movabsq $0x0F0F0F0F0F0F0F0F, %r9
    and     %r9, %rax                     # per-byte nibble sums
    movabsq $0x0101010101010101, %r9
    imulq   %r9, %rax                     # sum bytes into top byte
    shr     $56, %rax
    mov     %rax, (%rdx)

    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltail

.Ldone:
    ret

    .size popcount, .-popcount

    .section .rodata
    .balign 32
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .balign 32
.Lm0f:
    .long 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F
    .long 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F
    .balign 32
.Lonesb:
    .long 0x01010101, 0x01010101, 0x01010101, 0x01010101
    .long 0x01010101, 0x01010101, 0x01010101, 0x01010101
    .balign 32
.Lonesw:
    .word 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .balign 32
.Lperm:
    .long 0,1,4,5,0,1,4,5
