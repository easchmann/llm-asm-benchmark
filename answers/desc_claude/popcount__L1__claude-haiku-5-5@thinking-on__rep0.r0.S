/* popcount.S
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = number of 1 bits in a[i], for 0 <= i < n.
 *
 * Main loop: 4 elements per iteration using AVX2.
 *   - Split each byte into low and high nibbles.
 *   - Look up each nibble's popcount with vpshufb.
 *   - Add the two lookups to get per-byte counts (0..8).
 *   - vpsadbw against zero sums each group of 8 bytes into a 64-bit lane,
 *     which is exactly the popcount of the corresponding element.
 * Tail (0..3 remaining elements): scalar SWAR popcount, no POPCNT needed.
 */

        .section .rodata
        .align 32
.Llut:                                  /* popcount of nibble 0..15, repeated per 128-bit lane */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .align 32
.Lnibmask:
        .fill 32, 1, 0x0f

        .text
        .globl popcount
        .type  popcount, @function

popcount:
        /* rdi = n, rsi = a, rdx = counts, rax = i */
        xor     %eax, %eax
        vmovdqu .Llut(%rip), %ymm4
        vmovdqu .Lnibmask(%rip), %ymm5
        vpxor   %ymm6, %ymm6, %ymm6     /* zero vector for vpsadbw */

.Lvec_loop:
        lea     4(%rax), %rcx           /* need i+4 <= n */
        cmp     %rdi, %rcx
        jg      .Lvec_done

        vmovdqu (%rsi,%rax,8), %ymm0    /* load a[i..i+3] */
        vpsrlw  $4, %ymm0, %ymm1        /* high nibbles shifted down */
        vpand   %ymm5, %ymm0, %ymm0     /* low nibbles */
        vpand   %ymm5, %ymm1, %ymm1     /* high nibbles */
        vpshufb %ymm0, %ymm4, %ymm2     /* popcount of low nibbles */
        vpshufb %ymm1, %ymm4, %ymm3     /* popcount of high nibbles */
        vpaddb  %ymm3, %ymm2, %ymm2     /* per-byte popcount */
        vpsadbw %ymm6, %ymm2, %ymm2     /* sum bytes within each qword */
        vmovdqu %ymm2, (%rdx,%rax,8)    /* store counts[i..i+3] */

        mov     %rcx, %rax              /* i += 4 */
        jmp     .Lvec_loop

.Lvec_done:
        vzeroupper

.Ltail_loop:
        cmp     %rdi, %rax
        jge     .Ldone

        mov     (%rsi,%rax,8), %rcx     /* x = a[i] */

        /* x = x - ((x >> 1) & 0x5555...) */
        mov     %rcx, %r9
        shr     $1, %r9
        movabs  $0x5555555555555555, %r8
        and     %r8, %r9
        sub     %r9, %rcx

        /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
        movabs  $0x3333333333333333, %r8
        mov     %rcx, %r9
        and     %r8, %r9
        shr     $2, %rcx
        and     %r8, %rcx
        add     %r9, %rcx

        /* x = (x + (x >> 4)) & 0x0f0f... */
        mov     %rcx, %r9
        shr     $4, %r9
        add     %r9, %rcx
        movabs  $0x0f0f0f0f0f0f0f0f, %r8
        and     %r8, %rcx

        /* total = (x * 0x0101...) >> 56 */
        movabs  $0x0101010101010101, %r8
        imul    %r8, %rcx
        shr     $56, %rcx

        mov     %rcx, (%rdx,%rax,8)     /* counts[i] = result */
        inc     %rax
        jmp     .Ltail_loop

.Ldone:
        ret

        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
