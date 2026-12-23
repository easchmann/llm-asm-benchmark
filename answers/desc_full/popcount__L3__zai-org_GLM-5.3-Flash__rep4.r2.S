# void popcount(long n, const unsigned long *a, long *counts)
# For each of the n 64-bit elements in a, store the number of set bits
# in the corresponding element of counts.
#
# Strategy:
#  - Process 4 unsigned longs (32 bytes) at a time with AVX2:
#      * split each byte into low/high nibbles
#      * vpshufb with a 16-entry nibble->popcount LUT
#      * vpaddb to combine the two halves
#      * vpsadbw with zero to sum the 8 per-byte counts of each qword
#  - Handle the remaining 0..3 elements with a scalar SWAR popcount loop.
#
# Note on the nibble split: vpsrlw shifts across byte boundaries within
# each 16-bit word. To avoid contamination from the neighbouring byte,
# the high nibbles are isolated by ANDing with 0xF0 *before* shifting
# right by 4 (the shifted-in high bits are then zeros), and afterwards
# masked with 0x0f.
#
# System V AMD64: %rdi = n, %rsi = a, %rdx = counts.
# All registers used (%rax, %rcx, %rdx, %rsi, %rdi, %r8-%r11) are
# caller-saved, so nothing needs to be preserved.

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    # %rcx = number of full 4-element (32-byte) blocks
    mov     %rdi, %rcx
    shr     $2, %rcx
    # %edi = number of leftover elements (0..3)
    and     $3, %edi

    vpxor   %ymm3, %ymm3, %ymm3             # %ymm3 = zero (for vpsadbw)
    vmovdqa .Lmask0f(%rip), %ymm5           # 0x0f per byte
    vmovdqa .Lmaskf0(%rip), %ymm4           # 0xf0 per byte
    vmovdqa .Llut(%rip), %ymm6              # nibble->count LUT

    test    %rcx, %rcx
    jz      .Ltail

.Lvec_loop:
    vmovdqu (%rsi), %ymm0                   # 4 qwords
    vpand   %ymm5, %ymm0, %ymm1             # low nibble of each byte
    vpand   %ymm4, %ymm0, %ymm2             # high nibbles kept in place
    vpsrlw  $4, %ymm2, %ymm2                # shift high nibbles down
    vpand   %ymm5, %ymm2, %ymm2             # clean high nibble of each byte
    vpshufb %ymm6, %ymm1, %ymm1             # per-byte count of low nibble
    vpshufb %ymm6, %ymm2, %ymm2             # per-byte count of high nibble
    vpaddb  %ymm2, %ymm1, %ymm1             # per-byte popcount
    vpsadbw %ymm3, %ymm1, %ymm1             # per-qword sums (4 lanes)
    vmovdqu %ymm1, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec_loop

.Ltail:
    test    %edi, %edi
    jz      .Ldone

    # SWAR constants for the scalar remainder loop
    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0f0f0f0f0f0f0f0f, %r10
    movabs  $0x0101010101010101, %r11

.Lscalar_loop:
    mov     (%rsi), %rax                    # x
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax                      # pairwise bit counts (2-bit)
    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r9, %rax
    and     %r9, %rcx
    add     %rcx, %rax                      # pairwise sums (4-bit)
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax                      # byte sums spread out
    and     %r10, %rax                      # one popcount per byte
    imul    %r11, %rax                      # gather into top byte
    shr     $56, %rax                       # total popcount of the qword
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %edi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .rodata
    .align 32
.Llut:
    # popcount of each nibble 0..15, duplicated to fill 32 bytes
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 32
.Lmask0f:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .align 32
.Lmaskf0:
    .quad 0xf0f0f0f0f0f0f0f0
    .quad 0xf0f0f0f0f0f0f0f0
    .quad 0xf0f0f0f0f0f0f0f0
    .quad 0xf0f0f0f0f0f0f0f0
