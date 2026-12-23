/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = a, rdx = counts
 *
 * Vector path: 4 elements (32 bytes) per iteration using AVX2
 * nibble-LUT popcount (vpshufb) + per-qword byte sums (vpsadbw).
 * Scalar tail (n % 4 elements) uses the classic bit-parallel method.
 */
    .text
    .globl popcount
    .type popcount, @function
popcount:
    cmp $4, %rdi
    jb .Lscalar                 # fewer than 4 elements -> scalar only

    vmovdqu .Lc_0f(%rip), %ymm5     # 0x0f in every byte
    vmovdqu .Lc_lut(%rip), %ymm6    # popcount(nibble), both 128-bit lanes
    vpxor %ymm7, %ymm7, %ymm7       # zero
    mov %rdi, %r11
    shr $2, %r11                    # number of full 4-element groups

.Lvec:
    vmovdqu (%rsi), %ymm0           # a[i..i+3]
    vpsrlw $4, %ymm0, %ymm2         # high nibbles (in word lanes)
    vpand %ymm5, %ymm0, %ymm1       # low nibbles
    vpand %ymm5, %ymm2, %ymm2       # high nibbles, cleaned
    vpshufb %ymm1, %ymm6, %ymm1     # popcnt of low nibbles
    vpshufb %ymm2, %ymm6, %ymm2     # popcnt of high nibbles
    vpaddb %ymm2, %ymm1, %ymm1      # popcnt of each byte
    vpsadbw %ymm7, %ymm1, %ymm3     # sums of 8 bytes -> 4 qwords
    vmovdqu %ymm3, (%rdx)           # counts[i..i+3]
    add $32, %rsi
    add $32, %rdx
    dec %r11
    jnz .Lvec

    vzeroupper
    and $3, %rdi                    # remaining elements
    jz .Lret

.Lscalar:                           # rdi = number of remaining elements
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10
    movabs $0x0101010101010101, %r11
.Lsloop:
    mov (%rsi), %rcx                # x
    mov %rcx, %rax
    shr $1, %rax
    and %r8, %rax
    sub %rax, %rcx                  # x -= (x>>1) & 0x55..
    mov %rcx, %rax
    shr $2, %rax
    and %r9, %rcx
    and %r9, %rax
    add %rax, %rcx                  # (x & 0x33..) + ((x>>2) & 0x33..)
    mov %rcx, %rax
    shr $4, %rax
    add %rax, %rcx
    and %r10, %rcx                  # (x + (x>>4)) & 0x0f..
    imul %r11, %rcx                 # per-byte sums -> top byte
    shr $56, %rcx
    mov %rcx, (%rdx)                # counts[i] = result
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lsloop
.Lret:
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 4
.Lc_0f:
    .fill 32, 1, 0x0f
.Lc_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .section .note.GNU-stack,"",@progbits
