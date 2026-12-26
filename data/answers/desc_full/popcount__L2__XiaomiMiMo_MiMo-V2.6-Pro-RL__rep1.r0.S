/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 *   counts[i] = popcount(a[i]),   0 <= i < n      (n >= 1)
 *
 * System V AMD64 ABI:
 *   %rdi = n,  %rsi = a,  %rdx = counts
 *
 * Implementation:
 *   - run-time CPUID/XGETBV dispatch: an AVX2 fast path (4 counts per
 *     iteration) if AVX2 and OS YMM state are available;
 *   - otherwise a pure SSE2 path (2 counts per iteration) that works on
 *     every x86-64 CPU;
 *   - a scalar SWAR tail handles the remaining 0..3 elements.
 *
 * No other function is called.  %rbx (callee-saved) is preserved around
 * CPUID, which clobbers %eax/%ebx/%ecx/%edx.
 */

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        movq    %rdx, %r8               /* r8 = counts (output)       */
        testq   %rdi, %rdi
        jle     .Ldone                  /* n <= 0: nothing to do      */

        /* ----------- detect AVX2 + OS support for YMM state -------- */
        movq    %rbx, %r11              /* %rbx is callee-saved       */
        movl    $1, %eax
        cpuid
        testl   $0x08000000, %ecx       /* CPUID.1:ECX[27] = OSXSAVE  */
        jz      .Lno_avx2
        testl   $0x10000000, %ecx       /* CPUID.1:ECX[28] = AVX      */
        jz      .Lno_avx2
        xorl    %ecx, %ecx
        xgetbv                          /* XCR0 -> %eax               */
        andl    $0x6, %eax              /* XMM(1) | YMM(2) state      */
        cmpl    $0x6, %eax
        jne     .Lno_avx2
        movl    $0, %eax
        cpuid                           /* highest standard leaf      */
        cmpl    $7, %eax
        jb      .Lno_avx2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* CPUID.7.0:EBX[5] = AVX2   */
        jz      .Lno_avx2
        movq    %r11, %rbx
        jmp     .Lavx2

.Lno_avx2:
        movq    %r11, %rbx

/* ================================================================
 * SSE2 path: 2 counts per iteration (portable x86-64 baseline)
 *   byte popcount by SWAR: subtract pairs, sum nibbles, sum halves,
 *   then PSADBW sums 8 bytes into each 64-bit lane.
 * ================================================================ */
        cmpq    $2, %rdi
        jb      .Lscalar_check
        pxor    %xmm0, %xmm0            /* zero for psadbw            */
        .p2align 4
.Lsse2_loop:
        movdqu  (%rsi), %xmm1           /* load 2 unsigned longs      */
        movdqa  %xmm1, %xmm2
        psrlw   $1, %xmm2
        pand    .Lmask55(%rip), %xmm2   /* (x >> 1) & 0x55..          */
        psubb   %xmm2, %xmm1
        movdqa  %xmm1, %xmm2
        psrlw   $2, %xmm2
        pand    .Lmask33(%rip), %xmm2
        pand    .Lmask33(%rip), %xmm1
        paddb   %xmm2, %xmm1
        movdqa  %xmm1, %xmm2
        psrlw   $4, %xmm2
        pand    .Lmask0f(%rip), %xmm2   /* (x >> 4) & 0x0f..          */
        paddb   %xmm2, %xmm1
        pand    .Lmask0f(%rip), %xmm1   /* per-byte popcount (<= 8)   */
        psadbw  %xmm0, %xmm1            /* sum 8 bytes per 64-bit lane*/
        movdqu  %xmm1, (%r8)            /* 2 counts                   */
        addq    $16, %rsi
        addq    $16, %r8
        subq    $2, %rdi
        cmpq    $2, %rdi
        jae     .Lsse2_loop
        jmp     .Lscalar_check

/* ================================================================
 * AVX2 path: 4 counts per iteration, nibble LUT + VPSADBW
 *   c = lut[x & 0x0f] + lut[(x >> 4) & 0x0f]  (per byte, max 8)
 *   vpsadbw against zero sums 8 bytes into each 64-bit lane.
 * ================================================================ */
        .p2align 4
.Lavx2:
        cmpq    $4, %rdi
        jb      .Lavx2_tail
        vmovdqu .Llut32(%rip), %ymm15   /* byte popcount LUT (x2)     */
        vmovdqu .Lmask0f32(%rip), %ymm14
        vpxor   %ymm13, %ymm13, %ymm13  /* zero for vpsadbw           */
        .p2align 4
.Lavx2_loop:
        vmovdqu (%rsi), %ymm0           /* load 4 unsigned longs      */
        vpsrlw  $4, %ymm0, %ymm1
        vpand   %ymm14, %ymm1, %ymm1    /* hi nibbles                 */
        vpand   %ymm14, %ymm0, %ymm2    /* lo nibbles                 */
        vpshufb %ymm1, %ymm15, %ymm1    /* lut[hi]                    */
        vpshufb %ymm2, %ymm15, %ymm2    /* lut[lo]                    */
        vpaddb  %ymm1, %ymm2, %ymm2     /* per-byte popcount          */
        vpsadbw %ymm13, %ymm2, %ymm2    /* 4 x 64-bit counts          */
        vmovdqu %ymm2, (%r8)            /* store 4 counts             */
        addq    $32, %rsi
        addq    $32, %r8
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lavx2_loop
.Lavx2_tail:
        vzeroupper

/* ================================================================
 * Scalar tail for the remaining 0..3 elements (SWAR popcount)
 * ================================================================ */
.Lscalar_check:
        testq   %rdi, %rdi
        jz      .Ldone
        .p2align 4
.Lscalar_loop:
        movq    (%rsi), %rax
        movq    %rax, %rcx
        shrq    %rcx
        movabs  $0x5555555555555555, %r10
        andq    %r10, %rcx
        subq    %rcx, %rax              /* x - ((x >> 1) & 0x55..)    */
        movq    %rax, %rcx
        shrq    $2, %rcx
        movabs  $0x3333333333333333, %r10
        andq    %r10, %rcx
        andq    %r10, %rax
        addq    %rcx, %rax              /* 2-bit sums                 */
        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax              /* before masking: 4-bit sums */
        movabs  $0x0f0f0f0f0f0f0f0f, %r10
        andq    %r10, %rax              /* 8-bit sums                 */
        movabs  $0x0101010101010101, %r10
        imulq   %r10, %rax
        shrq    $56, %rax               /* total popcount             */
        movq    %rax, (%r8)
        addq    $8, %rsi
        addq    $8, %r8
        decq    %rdi
        jnz     .Lscalar_loop

.Ldone:
        ret
        .size   popcount, .-popcount

        .section .rodata
        .align  32
.Lmask55:
        .fill   16, 1, 0x55
.Lmask33:
        .fill   16, 1, 0x33
.Lmask0f:
        .fill   16, 1, 0x0f
.Lmask0f32:
        .fill   32, 1, 0x0f
.Llut32:
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

        .section .note.GNU-stack,"",@progbits
