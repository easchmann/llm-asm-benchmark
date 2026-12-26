/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * System V AMD64:  rdi = n,  rsi = a,  rdx = counts
 *
 * counts[i] = number of 1-bits in a[i];  counts is output only and
 * never overlaps a.
 *
 * Fast path  (AVX2 + ymm state saved by the OS):
 *     4 elements (32 bytes) per iteration:
 *       low nibble of every byte  -> vpshufb table lookup
 *       high nibble of every byte -> vpshufb table lookup
 *       byte sums (vpaddb), then vpsadbw -> 4 qword sums -> counts
 *
 *     NOTE: vpshufb selects table[control & 0x0F] but produces 0 when
 *     bit 7 of the control byte is set, so the nibbles must be masked
 *     with 0x0F before the shuffle.
 *
 * Fallback / tail:
 *     64-bit SWAR popcount (no external calls, no POPCNT needed).
 *
 * Every SIMD instruction used is VEX encoded (they zero the upper YMM
 * halves), so no vzeroupper is required.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        pushq   %rbx                    /* CPUID destroys EBX        */
        movq    %rdx, %r11              /* counts; CPUID clobbers rdx */

        /* ---------- feature detection ---------- */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $(1 << 27), %ecx        /* OSXSAVE                   */
        jz      .Lscalar
        testl   $(1 << 28), %ecx        /* AVX                       */
        jz      .Lscalar
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                /* XMM|YMM state enabled?    */
        cmpl    $6, %eax
        jne     .Lscalar
        xorl    %eax, %eax
        xorl    %ecx, %ecx
        cpuid
        cmpl    $7, %eax                /* leaf 7 present?           */
        jb      .Lscalar
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $(1 << 5), %ebx         /* AVX2                      */
        jz      .Lscalar

        /* ---------- vector loop: 4 words (32 bytes) per pass ---------- */
        movq    %rsi, %rax              /* read pointer              */
        movq    %rdi, %r8               /* n                         */
        shrq    $2, %r8                 /* n / 4                     */
        je      .Ltail                  /* n < 4 -> scalar does all  */

        vmovdqu .Llut(%rip), %ymm4      /* nibble popcount table     */
        vmovdqu .Lmask(%rip), %ymm6     /* 0x0F in every byte        */
        vpxor   %ymm5, %ymm5, %ymm5
        .p2align 4
.Lloop4:
        vmovdqu (%rax), %ymm0           /* 4 unsigned longs          */
        vpand   %ymm6, %ymm0, %ymm1     /* low nibbles               */
        vpsrlq  $4, %ymm0, %ymm2
        vpand   %ymm6, %ymm2, %ymm2     /* high nibbles              */
        vpshufb %ymm1, %ymm4, %ymm1     /* popcount of low nibbles   */
        vpshufb %ymm2, %ymm4, %ymm2     /* popcount of high nibbles  */
        vpaddb  %ymm2, %ymm1, %ymm1     /* popcount of each byte     */
        vpsadbw %ymm5, %ymm1, %ymm1     /* 8 byte sums -> 4 qwords   */
        vmovdqu %ymm1, (%r11)           /* counts[i..i+3]            */
        addq    $32, %rax
        addq    $32, %r11
        decq    %r8
        jnz     .Lloop4

        andq    $3, %rdi                /* remaining elements (0..3) */

        /* ---------- scalar tail / fallback: SWAR popcount ---------- */
.Ltail:
        testq   %rdi, %rdi
        je      .Lreturn
        movabsq $0x5555555555555555, %rcx
        movabsq $0x3333333333333333, %rdx
        movabsq $0x0F0F0F0F0F0F0F0F, %rsi
        movabsq $0x0101010101010101, %rbx
        .p2align 4
.Lswar:
        movq    (%rax), %r8             /* v                         */
        movq    %r8, %r9
        shrq    $1, %r9
        andq    %rcx, %r9
        subq    %r9, %r8                /* 2-bit groups              */
        movq    %r8, %r9
        shrq    $2, %r9
        andq    %rdx, %r9
        andq    %rdx, %r8
        addq    %r9, %r8                /* 4-bit groups              */
        movq    %r8, %r9
        shrq    $4, %r9
        addq    %r9, %r8
        andq    %rsi, %r8               /* byte sums                 */
        imulq   %rbx, %r8               /* 0x0101.. * bytes          */
        shrq    $56, %r8                /* total sum                 */
        movq    %r8, (%r11)
        addq    $8, %rax
        addq    $8, %r11
        decq    %rdi
        jnz     .Lswar

.Lreturn:
        popq    %rbx
        ret

.Lscalar:
        movq    %rsi, %rax              /* no AVX2: SWAR over all n  */
        jmp     .Ltail

        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Llut:
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .p2align 5
.Lmask:
        .rept 32
        .byte 0x0F
        .endr

        .section .note.GNU-stack,"",@progbits
