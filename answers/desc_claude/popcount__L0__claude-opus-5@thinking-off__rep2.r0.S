/* call-id: 845135 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 calling convention:
 *   rdi = n       element count (n >= 1)
 *   rsi = a       const unsigned long *  (n elements, 64-bit each)
 *   rdx = counts  long *                 (n elements, output only, disjoint)
 *
 * Computes counts[i] = number of set bits in a[i] for i in [0, n).
 *
 * Bulk loop: AVX2 nibble-lookup popcount. Each byte's low and high nibbles
 * index a 16-entry table via vpshufb; the two partial counts are added to
 * give a per-byte popcount (0..8), then vpsadbw sums each aligned group of
 * 8 bytes directly into the matching 64-bit lane (0..64). Four results are
 * produced and stored per iteration.
 *
 * Tail loop: classic scalar SWAR popcount for the remaining n % 4 elements.
 *
 * Instruction sets: SSE2 / AVX / AVX2 only (no AVX-512).
 * No calls to other functions; only caller-saved registers are used.
 */

        .text
        .globl  popcount
        .type   popcount, @function

popcount:
        testq   %rdi, %rdi
        jle     .Lret                        /* defensive: n <= 0 */

        xorl    %eax, %eax                   /* rax = i = 0 */
        movq    %rdi, %r8                    /* r8 = n; rdi now free */

        cmpq    $4, %r8
        jb      .Ltail_setup                 /* fewer than 4 elements */

/* -------- build vector constants -------- */
        vpcmpeqd  %ymm0, %ymm0, %ymm0        /* 0xFF.. */
        vpsrlw    $12, %ymm0, %ymm6          /* 0x000F in each 16-bit word */
        vpackuswb %ymm6, %ymm6, %ymm6        /* 0x0F in every byte */

        vmovdqa     .Lnibble_table(%rip), %xmm7
        vinserti128 $1, %xmm7, %ymm7, %ymm7  /* LUT in both 128-bit lanes */

        vpxor     %xmm5, %xmm5, %xmm5        /* zero operand for vpsadbw */

        movq      %r8, %r9
        andq      $-4, %r9                   /* r9 = n & ~3 = vector bound */

/* -------- AVX2 main loop: 4 elements per iteration -------- */
        .align 16
.Lvec_loop:
        vmovdqu  (%rsi,%rax,8), %ymm0        /* a[i..i+3] */

        vpand    %ymm6, %ymm0, %ymm1         /* low nibble of each byte  */
        vpsrlw   $4, %ymm0, %ymm2
        vpand    %ymm6, %ymm2, %ymm2         /* high nibble of each byte */

        vpshufb  %ymm1, %ymm7, %ymm1         /* LUT[low]  */
        vpshufb  %ymm2, %ymm7, %ymm2         /* LUT[high] */
        vpaddb   %ymm2, %ymm1, %ymm1         /* per-byte popcount (0..8) */

        vpsadbw  %ymm5, %ymm1, %ymm1         /* per-qword popcount (0..64) */

        vmovdqu  %ymm1, (%rdx,%rax,8)        /* counts[i..i+3] */

        addq     $4, %rax
        cmpq     %r9, %rax
        jb       .Lvec_loop

        vzeroupper

/* -------- scalar SWAR tail for remaining n % 4 elements -------- */
.Ltail_setup:
        cmpq     %r8, %rax
        jae      .Lret

        movabsq  $0x5555555555555555, %r9
        movabsq  $0x3333333333333333, %r10
        movabsq  $0x0f0f0f0f0f0f0f0f, %r11

        .align 16
.Ltail_loop:
        movq     (%rsi,%rax,8), %rcx         /* v = a[i] */

        movq     %rcx, %rdi                  /* t = v */
        shrq     $1, %rdi
        andq     %r9, %rdi                   /* t = (v >> 1) & 0x5555... */
        subq     %rdi, %rcx                  /* v -= t */

        movq     %rcx, %rdi
        shrq     $2, %rdi
        andq     %r10, %rdi                  /* t = (v >> 2) & 0x3333... */
        andq     %r10, %rcx                  /* v &= 0x3333... */
        addq     %rdi, %rcx                  /* v += t */

        movq     %rcx, %rdi
        shrq     $4, %rdi
        addq     %rdi, %rcx                  /* v += v >> 4 */
        andq     %r11, %rcx                  /* v &= 0x0f0f... */

        /* horizontal byte sum without a 64-bit multiply constant register:
         * v += v >> 8; v += v >> 16; v += v >> 32; take low byte. */
        movq     %rcx, %rdi
        shrq     $8, %rdi
        addq     %rdi, %rcx

        movq     %rcx, %rdi
        shrq     $16, %rdi
        addq     %rdi, %rcx

        movq     %rcx, %rdi
        shrq     $32, %rdi
        addq     %rdi, %rcx

        andl     $0x7f, %ecx                 /* result is 0..64 */

        movq     %rcx, (%rdx,%rax,8)

        addq     $1, %rax
        cmpq     %r8, %rax
        jb       .Ltail_loop

.Lret:
        ret
        .size   popcount, .-popcount

        .section .rodata
        .align   16
.Lnibble_table:
        .byte    0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

        .section .note.GNU-stack,"",@progbits
