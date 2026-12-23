/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * System V AMD64 ABI:  rdi = n, rsi = a, rdx = counts
 *
 * Strategy
 * --------
 * Vector part (AVX2), 4 elements (32 bytes) per iteration:
 *   - nibble lookup table: lut[k] = number of set bits in nibble k
 *   - low  nibbles of all bytes via pand  with 0x0f
 *   - high nibbles via vpsrlw $4 (16-bit shift brings the high nibble
 *     of each byte into the low nibble of that same byte) followed by pand
 *   - vpshufb against the LUT and vpaddb give the popcount of every byte
 *   - vpsadbw against zero sums the 8 bytes of every 64-bit lane, i.e. it
 *     produces the popcount of each 64-bit element in the low 16 bits of
 *     the corresponding 64-bit lane (upper bits are zero) -- that is a
 *     perfectly valid 64-bit "long", so it can be stored directly.
 *
 * Scalar tail (0..3 elements), branch free integer popcount
 * (expansion x = (x & M0) + ((x >> 2) & M0) ...)
 * so no instruction outside the baseline x86-64 set is needed there.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        movq    %rdi, %r9               /* r9  = n & 3  (scalar tail count) */
        andq    $3, %r9
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n / 4  (vector chunks)    */
        je      .Ltail

        vmovdqa .Llut(%rip), %ymm4      /* nibble popcount LUT             */
        vmovdqa .Lmask(%rip), %ymm5     /* 0x0f0f... nibble mask           */
        vpxor   %ymm6, %ymm6, %ymm6     /* zero for vpsadbw                */

        .p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm0           /* 4 unsigned long elements        */

        vpand   %ymm5, %ymm0, %ymm1     /* low nibbles of every byte       */
        vpsrlw  $4, %ymm0, %ymm0        /* slide high nibbles into place   */
        vpand   %ymm5, %ymm0, %ymm2     /* high nibbles of every byte      */

        vpshufb %ymm1, %ymm4, %ymm1     /* popcount of each low  nibble    */
        vpshufb %ymm2, %ymm4, %ymm2     /* popcount of each high nibble    */
        vpaddb  %ymm2, %ymm1, %ymm1     /* popcount of each byte (0..8)    */

        vpsadbw %ymm6, %ymm1, %ymm1     /* sum bytes -> popcount per 64bit */
        vmovdqu %ymm1, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        addq    $-1, %rcx
        jnz     .Lloop

        .p2align 4
.Ltail:
        testq   %r9, %r9
        je      .Ldone

        .p2align 4
.Lscalar:
        movq    (%rsi), %rax            /* x                               */
        movq    %rax, %rcx
        movabs  $0x5555555555555555, %r8
        shrq    $1, %rcx
        andq    %r8, %rcx
        subq    %rcx, %rax              /* counts of bit pairs             */

        movq    %rax, %rcx
        movabs  $0x3333333333333333, %r8
        shrq    $2, %rcx
        andq    %r8, %rcx
        andq    %r8, %rax
        addq    %rcx, %rax              /* counts of nibbles               */

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        movabs  $0x0f0f0f0f0f0f0f0f, %r8
        andq    %r8, %rax               /* counts of bytes                 */

        movabs  $0x0101010101010101, %r8
        imulq   %r8, %rax
        shrq    $56, %rax               /* horizontal sum of the 8 bytes   */

        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $-1, %r9
        jnz     .Lscalar

.Ldone:
        ret
        .size   popcount, .-popcount


        .section .rodata
        .balign 32
.Llut:                                  /* popcount of 0x0 .. 0xF          */
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
        .quad   0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f

        .section .note.GNU-stack, "", @progbits
