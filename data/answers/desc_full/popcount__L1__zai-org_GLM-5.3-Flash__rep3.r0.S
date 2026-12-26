# popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
# Counts the set bits of each 64-bit element of a into counts.

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    # r11 = end of a, r10 = last address where a full 32-byte chunk starts
    lea     r11, [rsi + rdi*8]
    lea     r10, [r11 - 32]

    # Load vector constants
    vmovdqa ymm15, [rip + .Lpcnt_tbl]        # nibble popcount lookup table (both 128-bit lanes)
    vmovdqa ymm14, [rip + .Lmask0f]          # 0x0f per byte
    vpxor   ymm13, ymm13, ymm13              # zero

    cmp     rsi, r10
    ja      .Ltail_prep

    # ---- AVX2 main loop: 4 qwords (32 bytes) per iteration ----
.Lvloop:
    vmovdqu ymm0, [rsi]
    vpand   ymm1, ymm0, ymm14                # low nibble of each byte
    vpsrlq  ymm0, ymm0, 4
    vpand   ymm0, ymm0, ymm14                # high nibble of each byte
    vpshufb ymm1, ymm15, ymm1                # table lookup: bits per low nibble
    vpshufb ymm0, ymm15, ymm0                # table lookup: bits per high nibble
    vpaddb  ymm1, ymm1, ymm0                 # set-bit count of each byte
    vpsadbw ymm1, ymm1, ymm13                # sum of 8 bytes per 64-bit lane = bit count
    add     rsi, 32
    vmovdqu [rdx], ymm1                      # one 64-bit count per element
    add     rdx, 32
    cmp     rsi, r10
    jbe     .Lvloop

    # ---- Scalar tail (0..3 elements) using SWAR popcount ----
.Ltail_prep:
    movabs  r8,  0x5555555555555555
    movabs  r9,  0x3333333333333333
    movabs  rdi, 0x0f0f0f0f0f0f0f0f
    movabs  r10, 0x0101010101010101

.Ltail:
    cmp     rsi, r11
    jae     .Ldone

    mov     rax, [rsi]
    mov     rcx, rax
    shr     rcx, 1
    and     rcx, r8
    sub     rax, rcx                         # pairs of bits
    mov     rcx, rax
    shr     rcx, 2
    and     rax, r9
    and     rcx, r9
    add     rax, rcx                         # nibbles
    mov     rcx, rax
    shr     rcx, 4
    add     rax, rcx
    and     rax, rdi                         # bytes
    imul    rax, r10
    shr     rax, 56                          # sum of all bytes = bit count

    mov     [rdx], rax
    add     rsi, 8
    add     rdx, 8
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size popcount, . - popcount

    .section .rodata
    .align 32
.Lpcnt_tbl:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 32
.Lmask0f:
    .rept 32
    .byte 0x0f
    .endr
