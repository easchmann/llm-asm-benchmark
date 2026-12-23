# void popcount(long n, const unsigned long *a, long *counts);
#
#   %rdi = n
#   %rsi = a
#   %rdx = counts
#
# Eight elements per pass are handled with AVX2 registers.  For each YMM
# word holding four unsigned long values the code runs a SWAR popcount on
# the individual bytes: each byte finally holds how many of its eight bits
# are set (0 to 8).  The word shift steps are used instead of byte shifts;
# every bit that would leak from one byte to the next lands in a bit that is
# cleared by the mask of the next step, so each byte is still summed
# correctly.  vpsadbw then sums the eight byte counters inside every
# quadword, which is exactly the popcount of the input element in that
# quadword.  Whatever is left over (n mod 8) is handled with the same SWAR
# scheme in scalar 64 bit code, so no vector code is executed after the
# final vzeroupper.

    .text
    .globl  popcount
    .type   popcount, @function
    .p2align 4

popcount:
    movq    %rdi, %rcx
    shrq    $3, %rcx            # number of 8 element blocks
    movq    %rdi, %rax
    andq    $7, %rax            # number of tail elements

    testq   %rcx, %rcx
    je      .Ltail

    vmovdqu .LC5555(%rip), %ymm2
    vmovdqu .LC3333(%rip), %ymm3
    vmovdqu .LC0F0F(%rip), %ymm4
    vpxor   %ymm5, %ymm5, %ymm5

    .p2align 4
.Lblock:
    vmovdqu (%rsi), %ymm0       # a[k+0] .. a[k+3]
    vmovdqu 32(%rsi), %ymm1     # a[k+4] .. a[k+7]
    addq    $64, %rsi

    # popcount of the four values in ymm0
    vpsrlw  $1, %ymm0, %ymm6
    vpand   %ymm2, %ymm6, %ymm6
    vpsubb  %ymm6, %ymm0, %ymm0
    vpsrlw  $2, %ymm0, %ymm6
    vpand   %ymm3, %ymm0, %ymm0
    vpand   %ymm3, %ymm6, %ymm6
    vpaddb  %ymm6, %ymm0, %ymm0
    vpsrlw  $4, %ymm0, %ymm6
    vpaddb  %ymm6, %ymm0, %ymm0
    vpand   %ymm4, %ymm0, %ymm0
    vpsadbw %ymm5, %ymm0, %ymm0

    # popcount of the four values in ymm1
    vpsrlw  $1, %ymm1, %ymm7
    vpand   %ymm2, %ymm7, %ymm7
    vpsubb  %ymm7, %ymm1, %ymm1
    vpsrlw  $2, %ymm1, %ymm7
    vpand   %ymm3, %ymm1, %ymm1
    vpand   %ymm3, %ymm7, %ymm7
    vpaddb  %ymm7, %ymm1, %ymm1
    vpsrlw  $4, %ymm1, %ymm7
    vpaddb  %ymm7, %ymm1, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpsadbw %ymm5, %ymm1, %ymm1

    vmovdqu %ymm0, (%rdx)       # counts[k+0] .. counts[k+3]
    vmovdqu %ymm1, 32(%rdx)     # counts[k+4] .. counts[k+7]
    addq    $64, %rdx

    decq    %rcx
    jne     .Lblock

    vzeroupper

.Ltail:
    testq   %rax, %rax
    je      .Ldone

    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0F0F0F0F0F0F0F0F, %r10
    movabs  $0x0101010101010101, %r11

    .p2align 4
.Ltailloop:
    movq    (%rsi), %rcx        # x
    addq    $8, %rsi

    movq    %rcx, %rdi
    shrq    $1, %rdi
    andq    %r8, %rdi
    subq    %rdi, %rcx          # x = x - ((x >> 1) & 0x5555)

    movq    %rcx, %rdi
    shrq    $2, %rdi
    andq    %r9, %rdi
    andq    %r9, %rcx
    addq    %rdi, %rcx          # two bit group counts

    movq    %rcx, %rdi
    shrq    $4, %rdi
    addq    %rcx, %rdi
    andq    %r10, %rdi          # byte counts

    imulq   %r11, %rdi          # add all bytes into the top byte
    shrq    $56, %rdi

    movq    %rdi, (%rdx)
    addq    $8, %rdx

    decq    %rax
    jne     .Ltailloop

.Ldone:
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.LC5555:
    .rept 16
    .short 0x5555
    .endr
.LC3333:
    .rept 16
    .short 0x3333
    .endr
.LC0F0F:
    .rept 16
    .short 0x0F0F
    .endr

    .section .note.GNU-stack,"",@progbits
