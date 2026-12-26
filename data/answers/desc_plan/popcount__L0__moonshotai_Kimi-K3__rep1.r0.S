/*
 * popcount - count set bits in each element of an array
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 *
 * Main loop: AVX2 nibble-LUT popcount, 4 elements (32 bytes) per pass.
 * Tail loop: scalar Kernighan v &= v-1 for the remaining n & 3 elements.
 * Leaf function; no callee-saved registers touched.
 */

    .text
    .p2align 4
    .globl  popcount
    .type   popcount, @function
popcount:
    /* rcx = vector bound n & -4, rax = element index i */
    movq    %rdi, %rcx
    andq    $-4, %rcx
    xorl    %eax, %eax

    /* constants (loads are always safe; hoisted out of the loop) */
    vmovdqa .Lmask0f(%rip), %ymm7     /* per-byte 0x0F mask           */
    vmovdqa .Llut(%rip),    %ymm6     /* nibble popcounts, both lanes */
    vpxor   %ymm5, %ymm5, %ymm5       /* zero for vpsadbw             */

    /* ---- vector loop: 4 elements per iteration ---- */
    cmpq    %rcx, %rax
    jae     .Ltail_check

    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi,%rax,8), %ymm0      /* v = a[i .. i+3]              */
    vpsrlq  $4, %ymm0, %ymm1          /* high nibbles -> low position */
    vpand   %ymm7, %ymm0, %ymm0       /* isolate low nibbles          */
    vpand   %ymm7, %ymm1, %ymm1       /* isolate high nibbles         */
    vpshufb %ymm0, %ymm6, %ymm0       /* popcount(low nibbles)        */
    vpshufb %ymm1, %ymm6, %ymm1       /* popcount(high nibbles)       */
    vpaddb  %ymm1, %ymm0, %ymm0       /* per-byte counts, 0..8        */
    vpsadbw %ymm5, %ymm0, %ymm0       /* 4 x 64-bit counts, 0..64     */
    vmovdqu %ymm0, (%rdx,%rax,8)      /* counts[i .. i+3]             */
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

    /* ---- scalar tail: elements i = (n & -4) .. n-1 ---- */
.Ltail_check:
    cmpq    %rdi, %rax
    jae     .Ldone

.Ltail_loop:
    movq    (%rsi,%rax,8), %r8        /* v = a[i] */
    xorl    %r9d, %r9d                /* c = 0    */
.Lclear_bits:
    testq   %r8, %r8
    je      .Ltail_store
    leaq    -1(%r8), %r10
    andq    %r10, %r8                 /* v &= v - 1 */
    incq    %r9                       /* c++        */
    jmp     .Lclear_bits
.Ltail_store:
    movq    %r9, (%rdx,%rax,8)        /* counts[i] = c */
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail_loop

.Ldone:
    vzeroupper                        /* avoid SSE/AVX transition cost */
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lmask0f:
    .fill   32, 1, 0x0F
.Llut:                                /* popcount(0..15), duplicated per lane */
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .section .note.GNU-stack,"",@progbits
