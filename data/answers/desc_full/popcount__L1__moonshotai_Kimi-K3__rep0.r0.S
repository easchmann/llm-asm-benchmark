    .text
    .globl  popcount
    .type   popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
#
# Main loop processes 4 elements (32 bytes) per iteration with AVX2:
#   popcount via 16-entry nibble LUT + VPSHUFB, byte counts summed
#   per 64-bit lane with VPSADBW.  Scalar SWAR tail for n % 4.

popcount:
    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = n / 4 blocks
    andq    $3, %rdi                # rdi = n % 4 tail elements
    testq   %rcx, %rcx
    je      .Ltail

    vmovdqa .Llut(%rip), %ymm3      # nibble -> bit-count table (in both lanes)
    vmovdqa .Lmask(%rip), %ymm5     # 0x0f in every byte
    vpxor   %ymm4, %ymm4, %ymm4     # zero

    .p2align 4
.Lloop:
    vmovdqu (%rsi), %ymm0           # 4 input words
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm0, %ymm1     # low nibbles
    vpand   %ymm5, %ymm2, %ymm2     # high nibbles
    vpshufb %ymm1, %ymm3, %ymm1     # counts of low nibbles
    vpshufb %ymm2, %ymm3, %ymm2     # counts of high nibbles
    vpaddb  %ymm2, %ymm1, %ymm1     # per-byte popcounts
    vpsadbw %ymm4, %ymm1, %ymm1     # sum bytes of each 64-bit lane
    vmovdqu %ymm1, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lloop

    vzeroupper

.Ltail:
    testq   %rdi, %rdi
    je      .Ldone

.Ltail_loop:
    movq    (%rsi), %rax
    movq    %rax, %r9
    movabsq $0x5555555555555555, %r8
    shrq    $1, %r9
    andq    %r8, %r9
    subq    %r9, %rax               # x -= (x>>1) & 0x55...
    movq    %rax, %r9
    movabsq $0x3333333333333333, %r8
    shrq    $2, %r9
    andq    %r8, %rax
    andq    %r8, %r9
    addq    %r9, %rax               # x = (x&M) + ((x>>2)&M)
    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r8
    andq    %r8, %rax               # x = (x + x>>4) & 0x0f...
    movabsq $0x0101010101010101, %r8
    imulq   %r8, %rax
    shrq    $56, %rax               # total in top byte
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail_loop

.Ldone:
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Llut:
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
    .fill   32, 1, 0x0f

    .section .note.GNU-stack,"",@progbits
