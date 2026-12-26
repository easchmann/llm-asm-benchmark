/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 *   System V AMD64:   rdi = n,  rsi = a,  rdx = counts
 *
 * AVX2 path (when CPU + OS support it):
 *   process 4 qwords at a time:
 *     - split every byte into its low and high nibble
 *     - look up the nibble popcount with vpshufb (table = 0,1,1,2,...,4)
 *     - vpaddb sums the two nibble counts -> one count per byte
 *     - vpsadbw sums the 8 bytes of each 64-bit block and writes the sum
 *       into the low word of that block, zeroing the rest -> a vector of
 *       four 64-bit counts, which is stored straight into counts[].
 *   (the 32-byte table is repeated in both 128-bit AVX lanes, as required
 *    by vpshufb)
 *
 * Scalar fallback (also used for the trailing 0..3 elements): classic SWAR
 * popcount, no POPCNT/BMI2 needed.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .align  16
popcount:
        pushq   %rbx
        pushq   %rdx                    /* counts pointer survives cpuid/xgetbv */

        /* ---- feature detection: AVX2 + OS support for the YMM state ---- */
        movl    $1, %eax
        cpuid
        andl    $0x18000000, %ecx       /* ECX.27 OSXSAVE | ECX.28 AVX */
        cmpl    $0x18000000, %ecx
        jne     .Lscalar
        xorl    %ecx, %ecx
        .byte   0x0f, 0x01, 0xd0        /* xgetbv  -> edx:eax = XCR0 */
        andl    $0x6, %eax              /* bit1: XMM state, bit2: YMM state */
        cmpl    $0x6, %eax
        jne     .Lscalar
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* AVX2 (leaf 7:0, EBX bit 5) */
        je      .Lscalar

        popq    %rdx
        popq    %rbx

        /* ---------------- AVX2 path ---------------- */
        cmpq    $4, %rdi
        jb      .Lsloop                 /* 1..3 elements -> scalar tail */

        vmovdqa .Ltbl(%rip), %ymm8      /* nibble popcount table */
        vmovdqa .Lmaskf(%rip), %ymm9    /* 0x0f * 32 */
        vpxor   %ymm10, %ymm10, %ymm10  /* zero */

        movq    %rdi, %rcx
        andq    $3, %rdi                /* n & 3  -> scalar tail */
        shrq    $2, %rcx                /* n >> 2 -> blocks of 4 qwords */
        movq    %rdi, %r8               /* tail length */

        cmpq    $2, %rcx
        jb      .Loneblk

        .align  16
.Lpair:                                 /* two blocks (8 qwords) per turn */
        vmovdqu (%rsi), %ymm0
        vmovdqu 32(%rsi), %ymm1

        /* ---- 4 qwords from ymm0 ---- */
        vpand   %ymm9, %ymm0, %ymm2     /* low nibbles  */
        vpsrlw  $4, %ymm0, %ymm3
        vpand   %ymm9, %ymm3, %ymm3     /* high nibbles (word shift + mask) */
        vpshufb %ymm8, %ymm2, %ymm2
        vpshufb %ymm8, %ymm3, %ymm3
        vpaddb  %ymm3, %ymm2, %ymm2     /* bits set per byte */
        vpsadbw %ymm10, %ymm2, %ymm2    /* sum of 8 bytes -> one 64-bit count */
        vmovdqu %ymm2, (%rdx)

        /* ---- 4 qwords from ymm1 ---- */
        vpand   %ymm9, %ymm1, %ymm2
        vpsrlw  $4, %ymm1, %ymm3
        vpand   %ymm9, %ymm3, %ymm3
        vpshufb %ymm8, %ymm2, %ymm2
        vpshufb %ymm8, %ymm3, %ymm3
        vpaddb  %ymm3, %ymm2, %ymm2
        vpsadbw %ymm10, %ymm2, %ymm2
        vmovdqu %ymm2, 32(%rdx)

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $2, %rcx
        cmpq    $2, %rcx
        jae     .Lpair

.Loneblk:
        testq   %rcx, %rcx
        je      .Lavxdone

        vmovdqu (%rsi), %ymm0
        vpand   %ymm9, %ymm0, %ymm2
        vpsrlw  $4, %ymm0, %ymm3
        vpand   %ymm9, %ymm3, %ymm3
        vpshufb %ymm8, %ymm2, %ymm2
        vpshufb %ymm8, %ymm3, %ymm3
        vpaddb  %ymm3, %ymm2, %ymm2
        vpsadbw %ymm10, %ymm2, %ymm2
        vmovdqu %ymm2, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx

.Lavxdone:
        vzeroupper
        movq    %r8, %rdi               /* remaining elements */
        jmp     .Lsloop

        /* ---------------- scalar path ---------------- */
.Lscalar:
        popq    %rdx
        popq    %rbx

        .align  16
.Lsloop:
        movabs  $0x5555555555555555, %r8
        movabs  $0x3333333333333333, %r9
        movabs  $0x0F0F0F0F0F0F0F0F, %r10
        movabs  $0x0101010101010101, %r11
        testq   %rdi, %rdi
        je      .Ldone

        .align  16
.Lsbody:
        movq    (%rsi), %rcx
        movq    %rcx, %rax
        shrq    $1, %rax
        andq    %r8, %rax
        subq    %rax, %rcx              /* 2-bit partial counts */
        movq    %rcx, %rax
        shrq    $2, %rax
        andq    %r9, %rax
        andq    %r9, %rcx
        addq    %rax, %rcx              /* 4-bit counts */
        movq    %rcx, %rax
        shrq    $4, %rax
        addq    %rax, %rcx
        andq    %r10, %rcx              /* byte counts */
        imulq   %r11, %rcx
        shrq    $56, %rcx               /* sum of the 8 byte counts */
        movq    %rcx, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lsbody

.Ldone:
        ret
        .size   popcount, .-popcount

        .section .rodata
        .align  32
.Ltbl:  /* popcount of 0..15, repeated for both AVX2 128-bit lanes */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmaskf:
        .rept 32
        .byte 0x0f
        .endr
        .text
