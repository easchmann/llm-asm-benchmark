/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * SysV AMD64:  rdi = n, rsi = a, rdx = counts
 *
 * Algorithm:
 *   - 4 elements per iteration with AVX2:
 *       split every byte into nibbles, look up the nibble popcounts with
 *       VPSHUFB, add the two nibble results to get the popcount of each byte,
 *       then sum the 8 bytes of every 64-bit lane with VPSADBW against zero.
 *       The result of VPSADBW for an 8-byte group is the 64-bit sum, so each
 *       64-bit lane already holds the desired long value.
 *   - the remaining n % 4 elements are done in scalar code with the
 *     "v &= v - 1" trick from the reference implementation.
 *
 * Only caller-saved registers are used; no calls are made.
 */

        .text
        .globl  popcount
        .type   popcount, @function

popcount:
        cmpq    $4, %rdi
        jb      .Ltail_only             /* n < 4: scalar path handles everything */

        movq    %rdi, %rcx              /* rcx = n                       */
        shrq    $2, %rcx                /* rcx = n / 4  (vector trips)   */
        andq    $3, %rdi                /* rdi = n % 4  (scalar tail)    */

        /* constants                                     */
        vmovdqu .Ltab(%rip),    %ymm3   /* nibble popcount LUT, per lane */
        vmovdqu .Lmask0f(%rip), %ymm4   /* 0x0F0F0F0F0F0F0F0F            */
        vpxor   %ymm5, %ymm5, %ymm5     /* zero                          */

        .p2align 4
.Lvloop:
        vmovdqu (%rsi), %ymm0           /* ymm0 = a[i..i+3]                  */
        vpsrlq  $4, %ymm0, %ymm1        /* ymm1 = high nibbles               */
        vpand   %ymm4, %ymm0, %ymm0     /* ymm0 = low nibbles                */
        vpand   %ymm4, %ymm1, %ymm1     /* ymm1 = masked high nibbles        */
        vpshufb %ymm3, %ymm0, %ymm0     /* popcount of each low nibble       */
        vpshufb %ymm3, %ymm1, %ymm1     /* popcount of each high nibble      */
        vpaddb  %ymm1, %ymm0, %ymm0     /* popcount of each byte (0..8)      */
        vpsadbw %ymm5, %ymm0, %ymm0     /* sum 8 bytes in each 64-bit lane   */
        vmovdqu %ymm0, (%rdx)           /* counts[i..i+3]                    */
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lvloop

        /* fall through with rdi = remaining elements (0..3) */

.Ltail_only:
        testq   %rdi, %rdi
        je      .Lret

.Ltloop:
        movq    (%rsi), %rax            /* v = a[i]              */
        xorl    %ecx, %ecx              /* c = 0                 */
        testq   %rax, %rax
        je      .Lkdone
.Lkern:
        incq    %rcx                    /* c++                   */
        leaq    -1(%rax), %r8
        andq    %r8, %rax               /* v &= v - 1            */
        jnz     .Lkern
.Lkdone:
        movq    %rcx, (%rdx)            /* counts[i] = c         */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Ltloop

.Lret:
        vzeroupper
        ret

        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Ltab:                                  /* popcount of each nibble 0..15,
                                           repeated for both 128-bit lanes */
        .byte   0,1,1,2, 1,2,2,3, 1,2,2,3, 2,3,3,4
        .byte   0,1,1,2, 1,2,2,3, 1,2,2,3, 2,3,3,4
.Lmask0f:
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F

        .section .note.GNU-stack,"",@progbits
