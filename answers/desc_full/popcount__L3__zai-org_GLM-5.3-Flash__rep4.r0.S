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
# System V AMD64: rdi = n, rsi = a, rdx = counts.
# All registers used (rax, rcx, rdx, rsi, rdi, r8-r11) are caller-saved,
# so nothing needs to be preserved.

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    # rcx = number of full 4-element (32-byte) blocks
    mov     rcx, rdi
    shr     rcx, 2
    # edi = number of leftover elements (0..3)
    and     edi, 3

    vpxor   ymm3, ymm3, ymm3                 # ymm3 = zero (for vpsadbw)
    vmovdqa ymm5, [rip+.Lmask0f]             # ymm5 = 0x0f per byte
    vmovdqa ymm6, [rip+.Llut]                # ymm6 = nibble->count LUT

    test    rcx, rcx
    jz      .Ltail

.Lvec_loop:
    vmovdqu ymm0, [rsi]                      # 4 qwords
    vpand   ymm1, ymm0, ymm5                 # low nibble of each byte
    vpsrlw  ymm2, ymm0, 4                    # high nibble of each byte
    vpand   ymm2, ymm2, ymm5
    vpshufb ymm1, ymm1, ymm6                 # per-byte count of low nibble
    vpshufb ymm2, ymm2, ymm6                 # per-byte count of high nibble
    vpaddb  ymm1, ymm1, ymm2                 # per-byte popcount
    vpsadbw ymm1, ymm1, ymm3                 # per-qword sums (4 lanes)
    vmovdqu [rdx], ymm1
    add     rsi, 32
    add     rdx, 32
    dec     rcx
    jnz     .Lvec_loop

.Ltail:
    test    edi, edi
    jz      .Ldone

    # SWAR constants for the scalar remainder loop
    movabs  r8,  0x5555555555555555
    movabs  r9,  0x3333333333333333
    movabs  r10, 0x0f0f0f0f0f0f0f0f
    movabs  r11, 0x0101010101010101

.Lscalar_loop:
    mov     rax, [rsi]                       # x
    mov     rcx, rax
    shr     rcx, 1
    and     rcx, r8
    sub     rax, rcx                         # pairwise bit counts (2-bit)
    mov     rcx, rax
    shr     rcx, 2
    and     rax, r9
    and     rcx, r9
    add     rax, rcx                         # pairwise sums (4-bit)
    mov     rcx, rax
    shr     rcx, 4
    add     rax, rcx                         # byte sums spread out
    and     rax, r10                         # one popcount per byte
    imul    rax, r11                         # gather into top byte
    shr     rax, 56                          # total popcount of the qword
    mov     [rdx], rax
    add     rsi, 8
    add     rdx, 8
    dec     edi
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
