/* popcount: void popcount(long n, const unsigned long *a, long *counts)
 *   n      -> %rdi
 *   a      -> %rsi
 *   counts -> %rdx
 *
 * AVX2 nibble-lookup (vpshufb) + vpsadbw horizontal byte sums,
 * 4 qwords per iteration, scalar SWAR tail.
 */

        .section .rodata
        .align 32
.Lnib_lut:                      /* popcount of each 4-bit nibble, per 128-bit lane */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .align 32
.Lmask0f:
        .quad 0x0f0f0f0f0f0f0f0f
        .quad 0x0f0f0f0f0f0f0f0f
        .quad 0x0f0f0f0f0f0f0f0f
        .quad 0x0f0f0f0f0f0f0f0f

        .text
        .globl popcount
        .type  popcount, @function
popcount:
        testq   %rdi, %rdi
        jle     .Ldone

        xorl    %ecx, %ecx              /* i = 0 */

        movq    %rdi, %r8
        andq    $-4, %r8                /* vector limit = n & ~3 */
        jz      .Ltail

        vmovdqa .Lnib_lut(%rip), %ymm3  /* nibble table */
        vmovdqa .Lmask0f(%rip), %ymm4   /* 0x0f mask   */
        vpxor   %xmm5, %xmm5, %xmm5     /* zero        */

        .align 16
.Lloop4:
        vmovdqu (%rsi,%rcx,8), %ymm0    /* 4 x u64 */

        vpand   %ymm0, %ymm4, %ymm1     /* low nibbles  */
        vpsrlw  $4, %ymm0, %ymm0
        vpand   %ymm0, %ymm4, %ymm2     /* high nibbles */

        vpshufb %ymm1, %ymm3, %ymm1     /* table lookup */
        vpshufb %ymm2, %ymm3, %ymm2
        vpaddb  %ymm2, %ymm1, %ymm1     /* per-byte popcounts (0..8) */

        vpsadbw %ymm5, %ymm1, %ymm1     /* sum 8 bytes -> each qword */

        vmovdqu %ymm1, (%rdx,%rcx,8)

        addq    $4, %rcx
        cmpq    %r8, %rcx
        jb      .Lloop4

.Ltail:
        cmpq    %rdi, %rcx
        jae     .Ldone

        .align 16
.Ltailloop:
        movq    (%rsi,%rcx,8), %rax

        movq    %rax, %r9
        shrq    $1, %r9
        movabsq $0x5555555555555555, %r10
        andq    %r10, %r9
        subq    %r9, %rax               /* x -= (x>>1) & 0x5555... */

        movabsq $0x3333333333333333, %r10
        movq    %rax, %r9
        shrq    $2, %r9
        andq    %r10, %r9
        andq    %r10, %rax
        addq    %r9, %rax               /* (x&0x33..) + ((x>>2)&0x33..) */

        movq    %rax, %r9
        shrq    $4, %r9
        addq    %r9, %rax
        movabsq $0x0f0f0f0f0f0f0f0f, %r10
        andq    %r10, %rax              /* byte-wise counts */

        movabsq $0x0101010101010101, %r10
        imulq   %r10, %rax
        shrq    $56, %rax               /* sum of bytes */

        movq    %rax, (%rdx,%rcx,8)

        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Ltailloop

.Ldone:
        vzeroupper
        ret

        .size   popcount, .-popcount
        .section .note.GNU-stack,"",@progbits
