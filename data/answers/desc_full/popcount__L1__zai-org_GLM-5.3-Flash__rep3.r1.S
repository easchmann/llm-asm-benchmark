# void popcount(long n, const unsigned long *a, long *counts)
# %rdi = n, %rsi = a, %rdx = counts
# Counts the set bits of each 64-bit element of a into counts.

    .text
    .globl popcount
    .type popcount, @function
popcount:
    lea     (%rsi,%rdi,8), %r11          # %r11 = end of a
    lea     -32(%r11), %r10              # %r10 = last address where a full 32-byte chunk may start

    vmovdqa .Lpcnt_tbl(%rip), %ymm15     # nibble popcount lookup table (both 128-bit lanes)
    vmovdqa .Lmask0f(%rip), %ymm14       # 0x0f per byte
    vpxor   %ymm13, %ymm13, %ymm13       # zero

    cmp     %r10, %rsi
    ja      .Ltail_prep

    # ---- AVX2 main loop: 4 qwords (32 bytes) per iteration ----
.Lvloop:
    vmovdqu (%rsi), %ymm0
    vpand   %ymm14, %ymm0, %ymm1         # low nibble of each byte
    vpsrlq  $4, %ymm0, %ymm0
    vpand   %ymm14, %ymm0, %ymm0         # high nibble of each byte
    vpshufb %ymm1, %ymm15, %ymm1         # table lookup: bits per low nibble
    vpshufb %ymm0, %ymm15, %ymm0         # table lookup: bits per high nibble
    vpaddb  %ymm0, %ymm1, %ymm1          # set-bit count of each byte
    vpsadbw %ymm13, %ymm1, %ymm1         # sum of 8 bytes per 64-bit lane = bit count
    add     $32, %rsi
    vmovdqu %ymm1, (%rdx)                # one 64-bit count per element
    add     $32, %rdx
    cmp     %r10, %rsi
    jbe     .Lvloop

    # ---- Scalar tail (0..3 elements) using SWAR popcount ----
.Ltail_prep:
    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0f0f0f0f0f0f0f0f, %rdi
    movabs  $0x0101010101010101, %r10

.Ltail:
    cmp     %r11, %rsi
    jae     .Ldone

    mov     (%rsi), %rax
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax                   # pairs of bits
    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r9, %rax
    and     %r9, %rcx
    add     %rcx, %rax                   # nibbles
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %rdi, %rax                   # bytes
    imul    %r10, %rax
    shr     $56, %rax                    # sum of all bytes = bit count

    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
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
