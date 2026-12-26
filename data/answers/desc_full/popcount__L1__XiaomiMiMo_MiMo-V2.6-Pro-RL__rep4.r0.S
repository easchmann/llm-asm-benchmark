/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * System V AMD64 ABI:   %rdi = n,  %rsi = a,  %rdx = counts
 *
 * For every group of 4 (or 8) elements AVX2 does:
 *   1. split each byte in its two nibbles
 *   2. vpshufb with a 16-byte table yields the number of set bits of a nibble
 *   3. vpaddb adds both halves        -> popcount of every byte
 *   4. vpsadbw against a zero vector adds the 8 bytes of each qword and keeps the
 *      sum in the low 16 bits of that qword (the remaining 48 bits are zero), which
 *      is exactly the required zero-extended 64-bit result.
 * The (at most three) remaining elements are done with the classic SWAR popcount.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        testq   %rdi, %rdi
        jle     .Ldone

        /* number of elements handled by the vector loops (multiple of 4) */
        movq    %rdi, %r8
        andq    $-4, %r8
        jz      .Ltail_check

        /* constants: 16-byte nibble popcount table (once per 128-bit lane) and 0x0F */
        vmovdqu         .Lnibble_table(%rip), %ymm2
        vpbroadcastb    .Lnibble_mask(%rip), %ymm4
        vpxor           %ymm3, %ymm3, %ymm3          /* zero for vpsadbw */

        cmpq    $8, %r8
        jb      .Lvec4

        .p2align 4
.Lvec8:
        vmovdqu  (%rsi), %ymm0
        vmovdqu  32(%rsi), %ymm5
        vpand    %ymm4, %ymm0, %ymm1           /* low  nibbles -> ymm1 */
        vpand    %ymm4, %ymm5, %ymm6
        vpsrlw   $4, %ymm0, %ymm0
        vpsrlw   $4, %ymm5, %ymm5
        vpand    %ymm4, %ymm0, %ymm0           /* high nibbles -> ymm0 */
        vpand    %ymm4, %ymm5, %ymm5
        vpshufb  %ymm1, %ymm2, %ymm1           /* popcount(nibble)   */
        vpshufb  %ymm6, %ymm2, %ymm6
        vpshufb  %ymm0, %ymm2, %ymm0
        vpshufb  %ymm5, %ymm2, %ymm5
        vpaddb   %ymm1, %ymm0, %ymm0           /* popcount(byte)     */
        vpaddb   %ymm6, %ymm5, %ymm5
        vpsadbw  %ymm3, %ymm0, %ymm0           /* popcount(qword)    */
        vpsadbw  %ymm3, %ymm5, %ymm5
        vmovdqu  %ymm0, (%rdx)
        vmovdqu  %ymm5, 32(%rdx)
        addq     $64, %rsi
        addq     $64, %rdx
        subq     $8, %r8
        cmpq     $8, %r8
        jae      .Lvec8
        testq    %r8, %r8
        jz       .Ltail_check

        .p2align 4
.Lvec4:
        vmovdqu  (%rsi), %ymm0
        vpand    %ymm4, %ymm0, %ymm1
        vpsrlw   $4, %ymm0, %ymm0
        vpand    %ymm4, %ymm0, %ymm0
        vpshufb  %ymm1, %ymm2, %ymm1
        vpshufb  %ymm0, %ymm2, %ymm0
        vpaddb   %ymm1, %ymm0, %ymm0
        vpsadbw  %ymm3, %ymm0, %ymm0
        vmovdqu  %ymm0, (%rdx)
        addq     $32, %rsi
        addq     $32, %rdx
        subq     $4, %r8
        jnz      .Lvec4

.Ltail_check:
        movq    %rdi, %r8
        andq    $3, %r8
        jz      .Ldone

        .p2align 4
.Ltail:
        movq    (%rsi), %rax
        addq    $8, %rsi

        movq    %rax, %rcx
        shrq    $1, %rcx
        movabsq $0x5555555555555555, %r9
        andq    %r9, %rcx
        subq    %rcx, %rax                    /* 2-bit counts */

        movq    %rax, %rcx
        shrq    $2, %rcx
        movabsq $0x3333333333333333, %r10
        andq    %r10, %rcx
        andq    %r10, %rax
        addq    %rcx, %rax                    /* 4-bit counts */

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        movabsq $0x0F0F0F0F0F0F0F0F, %r9
        andq    %r9, %rax                     /* byte counts  */

        movabsq $0x0101010101010101, %r9
        imulq   %r9, %rax
        shrq    $56, %rax                     /* total popcount */

        movq    %rax, (%rdx)
        addq    $8, %rdx
        subq    $1, %r8
        jnz     .Ltail

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount


        .section .rodata
        .p2align 5
.Lnibble_table:                         /* popcount of every 4-bit value, twice */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibble_mask:
        .byte 0x0F

        .section .note.GNU-stack,"",@progbits
