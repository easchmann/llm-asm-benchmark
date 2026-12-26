/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * writes counts[i] = number of set bits of a[i], for i = 0 .. n-1
 *
 * System V AMD64 ABI:  n -> %rdi,  a -> %rsi,  counts -> %rdx
 *
 * AVX2 is used for the bulk of the work (4 words/iteration) after a
 * runtime CPUID/XGETBV check; a plain SSE2-free scalar path covers the
 * remainder and machines without AVX2.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .align  16
popcount:
        .cfi_startproc

        /* keep counts out of %rdx: cpu id clobbers %rax/%rbx/%rcx/%rdx */
        movq    %rdx, %r10

        /*
         * Runtime AVX2 detection:
         *   cpuid.1:ECX.OSXSAVE (bit 27)
         *   xgetbv: XCR0 bits 1..2 (XMM + YMM state enabled)
         *   cpuid.7.0:EBX.AVX2 (bit 5)
         */
        movl    $1, %eax
        cpuid
        testl   $0x08000000, %ecx
        jz      .Lscalar
        xorl    %ecx, %ecx
        xgetbv
        andl    $0x6, %eax
        cmpl    $0x6, %eax
        jne     .Lscalar
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx
        jz      .Lscalar

        /* ---------- AVX2 path: 4 words per iteration ---------- */

        /* constant masks; also kept in gprs for the scalar code below */
        movabsq $0x5555555555555555, %r8
        movabsq $0x3333333333333333, %r9
        movabsq $0x0f0f0f0f0f0f0f0f, %r11

        vpbroadcastq %r8,  %ymm1
        vpbroadcastq %r9,  %ymm2
        vpbroadcastq %r11, %ymm3
        movabsq $0x00000000000000ff, %rax
        vpbroadcastq %rax, %ymm4

        movq    %rdi, %rdx
        shrq    $2, %rdx                  /* number of full 4-word blocks */
        je      .Lavx2_tail

        .p2align 4
.Lavx2_loop:
        vmovdqu (%rsi), %ymm0
        addq    $32, %rsi

        /* (1) bit count of each 2-bit field */
        vpsrlq  $1, %ymm0, %ymm5
        vpand   %ymm1, %ymm5, %ymm5
        vpsubq  %ymm5, %ymm0, %ymm0

        /* (2) bit count of each 4-bit field */
        vpsrlq  $2, %ymm0, %ymm5
        vpand   %ymm2, %ymm0, %ymm0
        vpand   %ymm2, %ymm5, %ymm5
        vpaddb  %ymm5, %ymm0, %ymm0

        /* (3) bit count of each byte */
        vpsrlq  $4, %ymm0, %ymm5
        vpaddb  %ymm5, %ymm0, %ymm0
        vpand   %ymm3, %ymm0, %ymm0

        /* (4) sum the 8 byte counts of each 64-bit lane into its low byte */
        vpsrlq  $8, %ymm0, %ymm5
        vpaddq  %ymm5, %ymm0, %ymm0
        vpsrlq  $16, %ymm0, %ymm5
        vpaddq  %ymm5, %ymm0, %ymm0
        vpsrlq  $32, %ymm0, %ymm5
        vpaddq  %ymm5, %ymm0, %ymm0

        vpand   %ymm4, %ymm0, %ymm0
        vmovdqu %ymm0, (%r10)
        addq    $32, %r10

        decq    %rdx
        jne     .Lavx2_loop

.Lavx2_tail:
        vzeroupper                     /* leave clean upper ymm state */
        andl    $3, %edi               /* words left: n % 4 */
        /* fall through into the scalar code with 0..3 words remaining */

        /* ---------- scalar path: one word per iteration ---------- */
.Lscalar:                              /* %rdi = words left, %rsi = a, %r10 = counts */
        testq   %rdi, %rdi
        jle     .Ldone

        movabsq $0x5555555555555555, %r8
        movabsq $0x3333333333333333, %r9
        movabsq $0x0f0f0f0f0f0f0f0f, %r11

        .p2align 4
.Lscalar_loop:
        movq    (%rsi), %rcx
        addq    $8, %rsi

        movq    %rcx, %rax
        shrq    $1, %rax
        andq    %r8, %rax
        subq    %rax, %rcx              /* counts per 2-bit field */

        movq    %rcx, %rax
        shrq    $2, %rax
        andq    %r9, %rax
        andq    %r9, %rcx
        addq    %rax, %rcx              /* counts per 4-bit field */

        movq    %rcx, %rax
        shrq    $4, %rax
        addq    %rcx, %rax
        andq    %r11, %rax              /* counts per byte */

        movq    %rax, %rcx
        shrq    $8, %rcx
        addq    %rcx, %rax
        movq    %rax, %rcx
        shrq    $16, %rcx
        addq    %rcx, %rax
        movq    %rax, %rcx
        shrq    $32, %rcx
        addq    %rcx, %rax              /* total popcount */
        andl    $0xff, %eax

        movq    %rax, (%r10)
        addq    $8, %r10

        decq    %rdi
        jne     .Lscalar_loop

.Ldone:
        ret
        .cfi_endproc
        .size   popcount, .-popcount

        .section        .note.GNU-stack,"",@progbits
