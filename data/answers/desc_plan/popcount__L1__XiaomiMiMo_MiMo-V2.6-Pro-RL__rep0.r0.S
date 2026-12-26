/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 *   counts[i] <- number of 1 bits in a[i]   for i = 0 .. n-1
 *
 * x86-64, GNU assembler, AT&T syntax, System V ABI:
 *   rdi = n, rsi = a, rdx = counts
 *
 * Strategy:
 *   - Bulk path: 4 words (32 bytes) per iteration with AVX2.
 *       * split bytes into low / high nibbles,
 *       * vpshufb against a 16-entry popcount table (indices masked first,
 *         so the pshufb "bit 7 ? zero : index" rule is never triggered),
 *       * vpaddb -> per-byte popcounts (never overflows, max 8 per byte),
 *       * vpsadbw against zero sums the 8 bytes of each 64-bit lane exactly
 *         once, giving one 64-bit lane per input word; those lanes are stored
 *         verbatim as the four `long' results.
 *   - Tail path: the remaining n % 4 words (0..3) with the register-only SWAR
 *     method (no `popcnt' opcode: it is neither SSE2 nor AVX).
 *
 * Only caller-saved registers are used, so there is no prologue/epilogue, no
 * stack frame and no callee-saved register to preserve.  Unaligned accesses
 * through vmovdqu / vmovdqa; nothing is read or written past a[n-1] /
 * counts[n-1] because the vector loop covers the first 4*(n/4) elements and
 * the scalar loop covers exactly the leftover ones.  vzeroupper is issued on
 * all exits.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        movq    %rdi, %rcx                /* m = n / 4                    */
        shrq    $2, %rcx
        andq    $3, %rdi
        movq    %rdi, %r8                 /* r = n % 4                    */

        testq   %rcx, %rcx
        jz      .Ltail                    /* skip bulk path when m == 0   */

        /* ymm0 = nibble popcount LUT, ymm1 = 0x0f mask, ymm2 = zero       */
        vmovdqa .Llut(%rip), %ymm0
        vmovdqa .Lmask(%rip), %ymm1
        vpxor   %ymm2, %ymm2, %ymm2

        .p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm3             /* 4 words of input             */

        vpand   %ymm1, %ymm3, %ymm4       /* low nibbles                  */
        vpsrlw  $4, %ymm3, %ymm5
        vpand   %ymm1, %ymm5, %ymm5       /* high nibbles (mask required) */

        vpshufb %ymm4, %ymm0, %ymm6       /* popcount(low nibble)         */
        vpshufb %ymm5, %ymm0, %ymm7       /* popcount(high nibble)        */
        vpaddb  %ymm7, %ymm6, %ymm6       /* popcount of each byte        */

        vpsadbw %ymm2, %ymm6, %ymm7       /* popcount of each 64-bit word */
        vmovdqu %ymm7, (%rdx)             /* 4 `long' results             */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lloop

        /* ---- scalar tail: r = n % 4 elements, r in {0,1,2,3} ---- */
.Ltail:
        testq   %r8, %r8
        jz      .Ldone

        movabs  $0x5555555555555555, %r9
        movabs  $0x3333333333333333, %r10
        movabs  $0x0f0f0f0f0f0f0f0f, %r11
        movabs  $0x0101010101010101, %rdi  /* rdi (n) is free now          */

        .p2align 4
.Ltail_loop:
        movq    (%rsi), %rax

        movq    %rax, %rcx
        shrq    $1, %rcx
        andq    %r9, %rcx
        subq    %rcx, %rax                /* 2-bit pops                   */

        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r10, %rcx
        andq    %r10, %rax
        addq    %rcx, %rax                /* 4-bit pops                   */

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r11, %rax                /* byte pops (0..8 each byte)   */

        imulq   %rdi, %rax                /* sum of the 8 byte pops       */
        shrq    $56, %rax                 /* popcount of the 64-bit word  */

        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount


        .section .rodata
        .p2align 5
.Llut:
        /* popcount(i) for i = 0 .. 15, repeated twice for a 32-byte load   */
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
        .fill   32, 1, 0x0f

        .section .note.GNU-stack,"",@progbits
