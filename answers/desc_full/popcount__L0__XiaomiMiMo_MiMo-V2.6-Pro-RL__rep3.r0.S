/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 *   for (long i = 0; i < n; i++) counts[i] = popcount(a[i]);
 *
 * System V AMD64:  n -> %rdi,  a -> %rsi,  counts -> %rdx
 *
 * Method
 * ------
 * AVX2 path (used when CPU and OS provide 256 bit YMM state),
 * 4 x 64 bit values per step:
 *   1. classic SWAR popcount of every byte (the 32 bit lane operations give
 *      exactly the same per byte results as the 64 bit ones, because the
 *      masks keep the bits at the lane borders unused),
 *   2. vpsadbw against a zero vector adds up the 8 bytes of each 64 bit
 *      lane -- those sums are the popcounts of the 64 bit values and are
 *      stored directly as `long`.
 * The last 0..3 elements, and the whole array when AVX2 is unavailable,
 * use a scalar 64 bit SWAR popcount.  No library calls, no AVX-512.
 */

        /* count set bits of 4 consecutive u64 at \disp(%r9) and
           store them to \disp(%r10): needs %ymm5..%ymm8 preloaded */
        .macro  pcnt4   disp
        vmovdqu  \disp(%r9), %ymm0
        vpsrld   $1, %ymm0, %ymm1
        vpand    %ymm5, %ymm1, %ymm1
        vpsubd   %ymm1, %ymm0, %ymm0
        vpsrld   $2, %ymm0, %ymm1
        vpand    %ymm6, %ymm1, %ymm1
        vpand    %ymm6, %ymm0, %ymm2
        vpaddd   %ymm1, %ymm2, %ymm0
        vpsrld   $4, %ymm0, %ymm1
        vpaddd   %ymm1, %ymm0, %ymm0
        vpand    %ymm7, %ymm0, %ymm0
        vpsadbw  %ymm8, %ymm0, %ymm0
        vmovdqu  %ymm0, \disp(%r10)
        .endm

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        pushq   %rbx                    /* CPUID destroys %rbx            */

        /* move the arguments out of the registers CPUID/XGETBV clobber   */
        movq    %rdi, %r8               /* n                              */
        movq    %rsi, %r9               /* a                              */
        movq    %rdx, %r10              /* counts                         */

        /* ---------- AVX2 present and YMM state enabled by the OS? ------ */
        xorl    %eax, %eax
        cpuid                           /* %eax = highest standard leaf   */
        cmpl    $7, %eax
        jb      .Lscalar                /* no leaf 7 -> no AVX2           */

        movl    $1, %eax
        cpuid
        andl    $0x18000000, %ecx       /* OSXSAVE (27) and AVX (28)      */
        cmpl    $0x18000000, %ecx
        jne     .Lscalar

        xorl    %ecx, %ecx
        xgetbv                          /* %edx:%eax = XCR0               */
        andl    $6, %eax                /* XMM (bit 1) and YMM (bit 2)    */
        cmpl    $6, %eax
        jne     .Lscalar

        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* AVX2 (leaf 7, ebx bit 5)       */
        jz      .Lscalar

        /* ------------------------- AVX2 path -------------------------- */
        vmovdqu .Lc55(%rip), %ymm5
        vmovdqu .Lc33(%rip), %ymm6
        vmovdqu .Lc0f(%rip), %ymm7
        vpxor   %ymm8, %ymm8, %ymm8     /* zero vector                    */

        movq    %r8, %rdx               /* elements still to be done      */
        cmpq    $8, %rdx
        jb      .Lvec4

        .p2align 4
.Lvec8:
        pcnt4   0
        pcnt4   32
        addq    $64, %r9
        addq    $64, %r10
        subq    $8, %rdx
        cmpq    $8, %rdx
        jae     .Lvec8

.Lvec4:
        cmpq    $4, %rdx
        jb      .Lvec_done
        pcnt4   0
        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %rdx

.Lvec_done:
        vzeroupper
        jmp     .Lrem

        /* ----------------------- scalar path -------------------------- */
.Lscalar:
        movq    %r8, %rdx               /* all of them still to be done   */

        /* %rdx elements remain, %r9 -> next a[], %r10 -> next counts[]  */
.Lrem:
        testq   %rdx, %rdx
        jz      .Ldone
.Lrem_loop:
        movq    (%r9), %rax             /* v = a[i]                       */
        movq    %rax, %rcx
        shrq    $1, %rcx
        movabs  $0x5555555555555555, %rdi
        andq    %rdi, %rcx
        subq    %rcx, %rax              /* 2 bit group counts             */
        movq    %rax, %rcx
        shrq    $2, %rcx
        movabs  $0x3333333333333333, %rdi
        andq    %rdi, %rcx
        andq    %rdi, %rax
        addq    %rcx, %rax              /* nibble group counts            */
        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        movabs  $0x0f0f0f0f0f0f0f0f, %rdi
        andq    %rdi, %rax              /* per byte counts                */
        movabs  $0x0101010101010101, %rdi
        imulq   %rdi, %rax              /* sum of all 8 bytes -> top byte */
        shrq    $56, %rax
        movq    %rax, (%r10)            /* counts[i] = c                  */
        addq    $8, %r9
        addq    $8, %r10
        decq    %rdx
        jnz     .Lrem_loop

.Ldone:
        popq    %rbx
        ret
        .size   popcount, .-popcount

        /* ---------------------- 32 byte constants --------------------- */
        .section .rodata
        .p2align 5
.Lc55:  .quad   0x5555555555555555, 0x5555555555555555
        .quad   0x5555555555555555, 0x5555555555555555
.Lc33:  .quad   0x3333333333333333, 0x3333333333333333
        .quad   0x3333333333333333, 0x3333333333333333
.Lc0f:  .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

        .section .note.GNU-stack,"",@progbits
