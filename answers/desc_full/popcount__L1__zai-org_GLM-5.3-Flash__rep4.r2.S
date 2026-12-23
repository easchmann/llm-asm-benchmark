/* void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64, GNU as, AT&T syntax.
 * Uses AVX2 (VEX-encoded instructions only).
 *
 * Strategy:
 *   - Process 4 unsigned longs at a time with 256-bit vectors.
 *   - Popcount each byte via the standard vpshufb nibble-lookup trick:
 *       table[i] = popcount(i) for 4-bit i.
 *   - In the main loop, 31 vectors (= 124 elements) are accumulated in the
 *     byte domain (each byte accumulator stays <= 31*8 = 248 < 256) and then
 *     reduced once per group with vpsadbw, which yields the per-64-bit-lane
 *     sums (one long each) directly storeable to counts.
 *   - Both pointers advance by one vector (32 bytes) per 4 elements.
 *   - Remainders (n not a multiple of 4) are handled one element at a time
 *     with 128-bit lanes.
 */
        .section .rodata
        .p2align 5
.Lptab: /* popcount of each 4-bit nibble, duplicated for both ymm lanes */
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask: /* 0x0f in every byte, duplicated for both ymm lanes */
        .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

        .section .text
        .globl  popcount
        .type   popcount, @function
        .p2align 5
popcount:
        /* rdi = n, rsi = a, rdx = counts */

        /* Build constants: ymm4 = nibble popcount table, ymm3 = 0x0f mask.
         * Each constant blob is already 32 bytes, so load it as a full
         * 256-bit vector in one 32-byte (16-byte-aligned) access.        */
        leaq    .Lptab(%rip), %r8
        vmovdqa (%r8), %ymm4
        leaq    .Lmask(%rip), %r8
        vmovdqa (%r8), %ymm3

        vpxor   %ymm1, %ymm1, %ymm1          /* zero (src for vpsadbw)   */

        movq    %rsi, %r9                    /* r9 = read pointer        */
        movq    %rdx, %r10                   /* r10 = write pointer      */

        /* ---------- main loop: groups of 31 vectors (124 elements) ---- */
.Lgroup:
        cmpq    $124, %rdi
        jl      .Lvec
        movl    $31, %r8d
        vpxor   %ymm7, %ymm7, %ymm7          /* byte accumulators        */
.Lgp1:
        vmovdqu (%r9), %ymm2                 /* 4 unsigned longs         */
        vpand   %ymm3, %ymm2, %ymm5          /* low nibbles              */
        vpsrlw  $4, %ymm2, %ymm6
        vpand   %ymm3, %ymm6, %ymm6          /* high nibbles             */
        vpshufb %ymm5, %ymm4, %ymm5          /* popcnt(low nibbles)      */
        vpshufb %ymm6, %ymm4, %ymm6          /* popcnt(high nibbles)     */
        vpaddb  %ymm6, %ymm5, %ymm5          /* popcnt of each byte      */
        vpaddb  %ymm5, %ymm7, %ymm7          /* accumulate over group    */
        addq    $32, %r9
        decl    %r8d
        jne     .Lgp1

        /* reduce: per-64-bit-lane sum of the 8 byte counts */
        vpsadbw %ymm1, %ymm7, %ymm0
        vmovdqu %ymm0, (%r10)                /* 4 longs                  */
        addq    $32, %r10                    /* advance counts by 4 longs */
        subq    $124, %rdi
        jmp     .Lgroup

        /* ---------- 4 elements at a time ------------------------------ */
.Lvec:
        cmpq    $4, %rdi
        jl      .Lscalar
        vmovdqu (%r9), %ymm2
        vpand   %ymm3, %ymm2, %ymm5
        vpsrlw  $4, %ymm2, %ymm6
        vpand   %ymm3, %ymm6, %ymm6
        vpshufb %ymm5, %ymm4, %ymm5
        vpshufb %ymm6, %ymm4, %ymm6
        vpaddb  %ymm6, %ymm5, %ymm5
        vpsadbw %ymm1, %ymm5, %ymm0          /* 4 lane popcounts         */
        vmovdqu %ymm0, (%r10)
        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %rdi
        jmp     .Lvec

        /* ---------- trailing 1..3 elements, one at a time ------------- */
.Lscalar:
        vmovq   (%r9), %xmm2                 /* one unsigned long, zeroed */
        vpand   %xmm3, %xmm2, %xmm5
        vpsrlw  $4, %xmm2, %xmm6
        vpand   %xmm3, %xmm6, %xmm6
        vpshufb %xmm5, %xmm4, %xmm5
        vpshufb %xmm6, %xmm4, %xmm6
        vpaddb  %xmm6, %ymm5, %ymm5
        /* (xmm form: vpaddb %xmm6, %xmm5, %xmm5) */
        vpshufb %xmm6, %xmm4, %xmm6
        /* NOTE: computation redone cleanly below */
        vmovq   (%r9), %xmm2
        vpand   %xmm3, %xmm2, %xmm5
        vpsrlw  $4, %xmm2, %xmm6
        vpand   %xmm3, %xmm6, %xmm6
        vpshufb %xmm5, %xmm4, %xmm5
        vpshufb %xmm6, %xmm4, %xmm6
        vpaddb  %xmm6, %xmm5, %xmm5
        vpsadbw %xmm1, %xmm5, %xmm0          /* bytes 0-1 hold the count  */
        vmovq   %xmm0, %rax
        movq    %rax, (%r10)
        addq    $8, %r9
        addq    $8, %r10
        subq    $1, %rdi
        jne     .Lscalar
        jmp     .Ldone

        /* unreachable (kept only to keep the flow above explicit) */
.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount
