# popcount(long n, const unsigned long *a, long *counts)
# System V AMD64 ABI: rdi = n, rsi = a, rdx = counts
# n >= 1.
#
# Strategy: AVX2 256-bit SWAR popcount on chunks of 4 elements (32 bytes),
# then a scalar SWAR loop for the remaining n & 3 elements.
# No stack, no callee-saved registers, no calls.

        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        # rcx = n >> 2   (number of 4-element vector chunks)
        movq    %rdi, %rcx
        shrq    $2, %rcx
        # r8  = n & 3    (number of leftover scalar elements)
        movq    %rdi, %r8
        andq    $3, %r8

        # broadcast masks (32-bit patterns repeat with period 2/4/8 bits,
        # so a dword broadcast yields the exact 64-bit masks)
        vpbroadcastd .LCm1(%rip), %ymm2      # 0x5555555555555555
        vpbroadcastd .LCm2(%rip), %ymm3      # 0x3333333333333333
        vpbroadcastd .LCm4(%rip), %ymm4      # 0x0F0F0F0F0F0F0F0F
        vpxor   %ymm5, %ymm5, %ymm5          # zero vector

        testq   %rcx, %rcx
        jz      .Ltail

        # rsi = read cursor over a, rdx = write cursor over counts
.Lvloop:
        vmovdqu (%rsi), %ymm0

        # step 1: x = x - ((x >> 1) & 0x55..55)   [per 64-bit lane shift]
        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm2, %ymm1, %ymm1
        vpsubb  %ymm1, %ymm0, %ymm0

        # step 2: x = (x & 0x33..33) + ((x >> 2) & 0x33..33)
        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm3, %ymm1, %ymm1
        vpand   %ymm3, %ymm0, %ymm0
        vpaddb  %ymm1, %ymm0, %ymm0

        # step 3: x = (x + (x >> 4)) & 0x0F..0F   -> per-byte popcount
        vpsrlq  $4, %ymm0, %ymm1
        vpaddb  %ymm1, %ymm0, %ymm0
        vpand   %ymm4, %ymm0, %ymm0

        # step 4: horizontal byte sum over each 8-byte block (= one element)
        vpsadbw %ymm5, %ymm0, %ymm0

        # store the four 8-byte cells (count lives in the low 16 bits, rest 0)
        vmovdqu %ymm0, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvloop

.Ltail:
        testq   %r8, %r8
        jz      .Ldone

.Ltloop:
        movq    (%rsi), %rax

        # step 1: x = x - ((x >> 1) & 0x55..55)
        movq    %rax, %r9
        shrq    $1, %r9
        movabs  $0x5555555555555555, %r10
        andq    %r10, %r9
        subq    %r9, %rax

        # step 2: x = (x & 0x33..33) + ((x >> 2) & 0x33..33)
        movq    %rax, %r9
        shrq    $2, %r9
        movabs  $0x3333333333333333, %r10
        andq    %r10, %r9
        andq    %r10, %rax
        addq    %r9, %rax

        # step 3: x = (x + (x >> 4)) & 0x0F..0F
        movq    %rax, %r9
        shrq    $4, %r9
        addq    %r9, %rax
        movabs  $0x0F0F0F0F0F0F0F0F, %r10
        andq    %r10, %rax

        # step 4: horizontal byte sum by shift-and-add (result <= 64)
        movq    %rax, %r9
        shrq    $8, %r9
        addq    %r9, %rax
        movq    %rax, %r9
        shrq    $16, %r9
        addq    %r9, %rax
        movq    %rax, %r9
        shrq    $32, %r9
        addq    %r9, %rax
        andq    $0xFF, %rax

        movq    %rax, (%rdx)

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .Ltloop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .balign 4
.LCm1:  .long   0x55555555
.LCm2:  .long   0x33333333
.LCm4:  .long   0x0F0F0F0F

        .section .note.GNU-stack,"",@progbits
