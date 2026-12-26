# void popcount(long n, const unsigned long *a, long *counts)
#
# Reference semantics:
#   for (i = 0; i < n; i++) { v = a[i]; c = 0; while (v) { v &= v-1; c++; } counts[i] = c; }
#
# Main path : AVX2, processes 4 x 64-bit values per iteration using the
#             classic SWAR popcount pipeline, finished with a 3-level
#             byte-shuffle horizontal-add tree inside each 64-bit lane.
# Tail path : the remaining (n % 4) elements are done with a scalar
#             bit-stripping loop (no popcnt instruction needed).
# ABI       : System V AMD64, rdi = n, rsi = a, rdx = counts.

    .text
    .p2align 4
    .globl  popcount
    .type   popcount, @function
popcount:
    mov     %rdi, %r9
    and     $3, %r9                 # r9 = tail element count (n % 4)
    shr     $2, %rdi                # number of full 4-element blocks
    mov     %rdi, %rcx              # block loop counter

    vmovdqa .LCM1(%rip), %ymm8      # load constant vectors once
    vmovdqa .LCM2(%rip), %ymm9
    vmovdqa .LCM4(%rip), %ymm10
    vmovdqa .LCM8(%rip), %ymm11
    vmovdqa .LCSH1(%rip), %ymm12
    vmovdqa .LCSH2(%rip), %ymm13
    vmovdqa .LCSH3(%rip), %ymm14

    test    %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lloop:
    vmovdqu (%rsi), %ymm0           # 4 unsigned long values

    # ymm0 = ymm0 - ((ymm0 >> 1) & M1)        -> 2-bit field popcounts
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm8, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # ymm0 = (ymm0 & M2) + ((ymm0 >> 2) & M2) -> 4-bit field popcounts
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm9, %ymm1, %ymm1
    vpand   %ymm9, %ymm0, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0

    # ymm0 = (ymm0 + (ymm0 >> 4)) & M4        -> byte popcounts (0..8)
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm10, %ymm0, %ymm0

    # Horizontal byte sum inside every 64-bit lane: shuffle controls are
    # k^1, k^2 and k^4, so all pairs stay inside their own 64-bit lane.
    # All intermediate sums are <= 64, byte adds never carry across bytes.
    vpshufb %ymm12, %ymm0, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0
    vpshufb %ymm13, %ymm0, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0
    vpshufb %ymm14, %ymm0, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0

    # popcount now sits in the lowest byte of each 64-bit lane
    vpand   %ymm11, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jne     .Lloop

.Ltail:
    test    %r9, %r9
    je      .Ldone
.Ltail_loop:
    xor     %ecx, %ecx              # c = 0
    mov     (%rsi), %rax            # v = a[i]
.Lstrip:
    test    %rax, %rax
    je      .Lput
    lea     -1(%rax), %rdi
    and     %rdi, %rax              # v &= v - 1
    inc     %rcx                    # c++
    jmp     .Lstrip
.Lput:
    mov     %rcx, (%rdx)            # counts[i] = c
    add     $8, %rsi
    add     $8, %rdx
    dec     %r9
    jne     .Ltail_loop
.Ldone:
    vzeroupper
    ret

    .size   popcount, .-popcount

# ------------------------------------------------------------- constants
    .section .rodata
    .p2align 5
.LCM1:  .quad   0x5555555555555555, 0x5555555555555555
        .quad   0x5555555555555555, 0x5555555555555555
.LCM2:  .quad   0x3333333333333333, 0x3333333333333333
        .quad   0x3333333333333333, 0x3333333333333333
.LCM4:  .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
.LCM8:  .quad   0x00000000000000ff, 0x00000000000000ff
        .quad   0x00000000000000ff, 0x00000000000000ff
    .p2align 5
.LCSH1: .byte   1,0,3,2,5,4,7,6,  9,8,11,10,13,12,15,14
        .byte   1,0,3,2,5,4,7,6,  9,8,11,10,13,12,15,14
.LCSH2: .byte   2,3,0,1,6,7,4,5, 10,11, 8, 9,14,15,12,13
        .byte   2,3,0,1,6,7,4,5, 10,11, 8, 9,14,15,12,13
.LCSH3: .byte   4,5,6,7,0,1,2,3, 12,13,14,15, 8, 9,10,11
        .byte   4,5,6,7,0,1,2,3, 12,13,14,15, 8, 9,10,11

    .section .note.GNU-stack,"",@progbits
