/* popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = number of set bits in a[i], for 0 <= i < n.
 *
 * Main loop: AVX2, four elements per iteration. Per-byte popcounts come
 * from a PSHUFB nibble lookup, and VPSADBW sums each qword's bytes.
 * Tail: branch-free SWAR popcount on the general-purpose registers.
 *
 * Only SSE2/AVX/AVX2 and base x86-64 instructions are used. No POPCNT,
 * no AVX-512, no calls.
 */

        .section .rodata
        .p2align 5
.Lnibble_tab:                       /* popcount of 0..15, duplicated per 128-bit lane */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibble_mask:
        .fill 32, 1, 0x0f

        .text
        .globl popcount
        .type popcount, @function
popcount:
        /* rdi = n, rsi = a, rdx = counts */
        vmovdqa .Lnibble_tab(%rip), %ymm7
        vmovdqa .Lnibble_mask(%rip), %ymm6
        vpxor   %xmm5, %xmm5, %xmm5          /* ymm5 = 0 */

        xorl    %ecx, %ecx                   /* i = 0 */
        movq    %rdi, %r8
        subq    $4, %r8                      /* r8 = n - 4 */

        cmpq    %r8, %rcx
        jg      .Ltail                       /* fewer than 4 elements */

.Lvec_loop:
        vmovdqu (%rsi,%rcx,8), %ymm0         /* a[i..i+3] */
        vpand   %ymm6, %ymm0, %ymm1          /* low nibbles */
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm6, %ymm2, %ymm2          /* high nibbles */
        vpshufb %ymm1, %ymm7, %ymm1          /* per-byte count of low nibbles */
        vpshufb %ymm2, %ymm7, %ymm2          /* per-byte count of high nibbles */
        vpaddb  %ymm2, %ymm1, %ymm1          /* per-byte popcount, 0..8 */
        vpsadbw %ymm5, %ymm1, %ymm1          /* sum bytes into each qword */
        vmovdqu %ymm1, (%rdx,%rcx,8)         /* counts[i..i+3] */
        addq    $4, %rcx
        cmpq    %r8, %rcx
        jle     .Lvec_loop

.Ltail:
        cmpq    %rdi, %rcx
        jge     .Ldone

.Lscalar_loop:
        movq    (%rsi,%rcx,8), %rax          /* v */

        /* x = v - ((v >> 1) & 0x5555...) */
        movq    %rax, %r8
        shrq    $1, %r8
        movabsq $0x5555555555555555, %r9
        andq    %r9, %r8
        subq    %r8, %rax

        /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
        movabsq $0x3333333333333333, %r9
        movq    %rax, %r8
        andq    %r9, %rax
        shrq    $2, %r8
        andq    %r9, %r8
        addq    %r8, %rax

        /* x = (x + (x >> 4)) & 0x0f0f...  */
        movq    %rax, %r8
        shrq    $4, %r8
        addq    %r8, %rax
        movabsq $0x0f0f0f0f0f0f0f0f, %r9
        andq    %r9, %rax

        /* total = (x * 0x0101...) >> 56 */
        movabsq $0x0101010101010101, %r9
        imulq   %r9, %rax
        shrq    $56, %rax

        movq    %rax, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
