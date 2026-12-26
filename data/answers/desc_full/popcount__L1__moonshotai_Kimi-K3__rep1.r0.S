# void popcount(long n, const unsigned long *a, long *counts)
#
#   rdi = n
#   rsi = a
#   rdx = counts
#
# counts[i] = popcount(a[i]) for i in [0, n).
#
# Main loop processes 4 elements per iteration with AVX2:
#   split each byte into its two nibbles, look up the popcount of
#   every nibble with vpshufb, add the nibble popcounts, then use
#   vpsadbw against zero to sum the eight byte-counts of each
#   64-bit element.  The remaining 0..3 elements are handled with
#   the scalar popcnt instruction.

    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    movq    %rdi, %rcx
    shrq    $2, %rcx                      # rcx = n / 4 vector iterations
    jz      .Ltail

    vmovdqa .Lnibble_popcnt(%rip), %ymm4  # popcnt(i), i = 0..15, in both lanes
    vmovdqa .Llow_nibble(%rip), %ymm5     # 0x0f in every byte
    vpxor   %xmm6, %xmm6, %xmm6           # zero (all of ymm6)

    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi), %ymm0                 # 4 x 64-bit inputs
    addq    $32, %rsi
    vpand   %ymm5, %ymm0, %ymm1           # low nibbles of each byte
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2           # high nibbles of each byte
    vpshufb %ymm1, %ymm4, %ymm1           # popcount of low nibbles
    vpshufb %ymm2, %ymm4, %ymm2           # popcount of high nibbles
    vpaddb  %ymm2, %ymm1, %ymm1           # per-byte popcounts (0..8)
    vpsadbw %ymm6, %ymm1, %ymm1           # sum 8 bytes of each qword -> 4 counts
    vmovdqu %ymm1, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_loop

.Ltail:
    andl    $3, %edi                      # n % 4 remaining elements
    jz      .Ldone
.Lscalar_loop:
    movq    (%rsi), %rax
    addq    $8, %rsi
    popcntq %rax, %rax
    movq    %rax, (%rdx)
    addq    $8, %rdx
    decl    %edi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lnibble_popcnt:
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Llow_nibble:
    .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

    .section .note.GNU-stack,"",@progbits
