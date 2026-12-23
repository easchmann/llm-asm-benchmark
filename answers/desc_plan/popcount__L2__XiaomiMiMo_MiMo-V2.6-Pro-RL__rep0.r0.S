/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 *   counts[i] = popcount64(a[i])  for 0 <= i < n,  n >= 1
 *
 * System V AMD64 ABI:  n = %rdi,  a = %rsi,  counts = %rdx
 *
 * Vector body (AVX2, 32 bytes = 4 elements per iteration):
 *   - low/high nibbles of each byte -> vpshufb nibble LUT -> byte popcounts
 *   - vpsadbw against zero: one 64-bit sum per 8 bytes = one element's
 *     popcount, laid out exactly like the `long` records of counts, so the
 *     result is stored with a plain 32-byte store.
 * Tail: 0..3 elements with a branchless 64-bit SWAR popcount.
 * All loads/stores are unaligned and stay inside a[0..n-1] / counts[0..n-1].
 * Only caller-saved registers are used; no calls, no stack frame.
 */

        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        /* constants: nibble popcount LUT and the 0x0F mask */
        vmovdqa   .LCnib(%rip), %ymm5
        vmovdqa   .LCmask(%rip), %ymm6
        vpxor     %ymm7, %ymm7, %ymm7          /* zero for vpsadbw */

        movq    %rdi, %rcx
        shrq    $2, %rcx                       /* k = n / 4          */
        andq    $3, %rdi                       /* r = n % 4          */
        testq   %rcx, %rcx
        jz      .Ltail

        .p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm0                  /* 4 unsigned longs   */
        vpand   %ymm6, %ymm0, %ymm1            /* low  nibbles       */
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm6, %ymm2, %ymm2            /* high nibbles       */
        vpshufb %ymm5, %ymm1, %ymm1            /* LUT: popcnt(nib)   */
        vpshufb %ymm5, %ymm2, %ymm2
        vpaddb  %ymm2, %ymm1, %ymm3            /* byte popcounts     */
        vpsadbw %ymm7, %ymm3, %ymm4            /* 4 x 64-bit sums    */
        vmovdqu %ymm4, (%rdx)                  /* counts[4j..4j+3]   */
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lloop

.Ltail:
        testq   %rdi, %rdi
        jz      .Ldone
        movabsq $0x5555555555555555, %r9
        movabsq $0x3333333333333333, %r10
        movabsq $0x0F0F0F0F0F0F0F0F, %r11
        movabsq $0x0101010101010101, %r8

        .p2align 4
.Ltailloop:
        movq    (%rsi), %rax
        movq    %rax, %rcx
        shrq    $1, %rcx
        andq    %r9, %rcx
        subq    %rcx, %rax                     /* x -= (x>>1) & 0x55.. */
        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r10, %rcx
        andq    %r10, %rax
        addq    %rcx, %rax                     /* nibble sums          */
        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r11, %rax                     /* byte sums            */
        imulq   %r8, %rax                      /* move total to top    */
        shrq    $56, %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Ltailloop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.LCnib:
        /* 16-entry nibble popcount table, duplicated per 128-bit lane
           because vpshufb works lane-locally */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.LCmask:
        .fill 32, 1, 0x0f

        .section .note.GNU-stack,"",@progbits
