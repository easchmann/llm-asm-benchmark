/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * For every 64-bit element of a[] the number of set bits is written to the
 * corresponding slot of counts[] as a 64-bit value (0 .. 64).
 *
 * x86-64 System V AMD64 ABI:  rdi = n, rsi = a, rdx = counts
 *
 * Strategy
 * --------
 * Hacker's Delight / SWAR byte-wise popcount:
 *
 *      x = x - ((x >> 1) & 0x5555...)
 *      x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
 *      x = (x + (x >> 4)) & 0x0f0f...
 *
 * leaves 8 byte-sized counters (each 0..8) inside every 64-bit word.
 * PSADBW against a zero register adds the 8 bytes of each 64-bit slot and
 * zero-extends the sum, i.e. the resulting 64-bit slots already contain
 * exactly the values to be stored in counts[].
 *
 * Fast path: 4 elements per turn with AVX2 (used only when CPUID/XGETBV
 * confirm real AVX2 + YMM OS support), otherwise 2 elements per turn with
 * SSE2 (always available on x86-64).  A scalar loop handles the tail.
 *
 * No stack frame and no calls: all state lives in caller-saved registers,
 * %rbx is saved/restored around CPUID only.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 5

popcount:
        movq    %rdi, %r8               /* r8  = elements left to process */
        movq    %rsi, %r9               /* r9  = read pointer               */
        movq    %rdx, %r10              /* r10 = write pointer              */

        /* ---------------- feature detection (AVX2 / YMM) -------------- */

        xorl    %eax, %eax
        xorl    %ecx, %ecx
        movq    %rbx, %r11
        cpuid                           /* EAX = highest basic CPUID leaf */
        movq    %r11, %rbx
        cmpl    $7, %eax
        jb      .Lsse2                   /* leaf 7 unsupported -> SSE2    */

        movl    $1, %eax
        xorl    %ecx, %ecx
        movq    %rbx, %r11
        cpuid                           /* ECX = feature flags           */
        movq    %r11, %rbx
        movl    %ecx, %eax
        andl    $0x18000000, %eax       /* OSXSAVE (bit 27) | AVX (28)   */
        cmpl    $0x18000000, %eax
        jne     .Lsse2

        xorl    %ecx, %ecx
        xgetbv                          /* EDX:EAX = XCR0                */
        andl    $6, %eax                /* XMM (bit 1) + YMM (bit 2)     */
        cmpl    $6, %eax
        jne     .Lsse2

        movl    $7, %eax
        xorl    %ecx, %ecx
        movq    %rbx, %r11
        cpuid
        movq    %r11, %rbx
        testl   $0x20, %ebx             /* AVX2 = leaf 7, EBX bit 5      */
        je      .Lsse2

        /* ------------------- AVX2: 4 elements per turn ---------------- */

.Lavx2:
        cmpq    $4, %r8
        jb      .Ltail
        .p2align 4
.Lavx2_loop:
        vmovdqu (%r9), %ymm0

        vpsrlq  $1, %ymm0, %ymm1
        vpand   LC55(%rip), %ymm1, %ymm1
        vpsubq  %ymm1, %ymm0, %ymm0

        vpsrlq  $2, %ymm0, %ymm1
        vpand   LC33(%rip), %ymm1, %ymm1
        vpand   LC33(%rip), %ymm0, %ymm0
        vpaddb  %ymm1, %ymm0, %ymm0

        vpsrlq  $4, %ymm0, %ymm1
        vpaddb  %ymm1, %ymm0, %ymm0
        vpand   LC0F(%rip), %ymm0, %ymm0

        vpxor   %ymm1, %ymm1, %ymm1
        vpsadbw %ymm1, %ymm0, %ymm0     /* 4 x (sum of 8 byte counters) */
        vmovdqu %ymm0, (%r10)

        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lavx2_loop
        jmp     .Ltail

        /* ------------------- SSE2: 2 elements per turn ---------------- */

.Lsse2:
        cmpq    $2, %r8
        jb      .Ltail
        .p2align 4
.Lsse2_loop:
        movdqu  (%r9), %xmm0

        movdqa  %xmm0, %xmm1
        psrlq   $1, %xmm1
        pand    LC55(%rip), %xmm1
        psubq   %xmm1, %xmm0

        movdqa  %xmm0, %xmm1
        psrlq   $2, %xmm1
        pand    LC33(%rip), %xmm1
        pand    LC33(%rip), %xmm0
        paddb   %xmm1, %xmm0

        movdqa  %xmm0, %xmm1
        psrlq   $4, %xmm1
        paddb   %xmm1, %xmm0
        pand    LC0F(%rip), %xmm0

        pxor    %xmm2, %xmm2
        psadbw  %xmm2, %xmm0            /* 2 x (sum of 8 byte counters) */
        movdqu  %xmm0, (%r10)

        addq    $16, %r9
        addq    $16, %r10
        subq    $2, %r8
        cmpq    $2, %r8
        jae     .Lsse2_loop

        /* ---------------------- scalar tail ------------------------- */
        /* 0..3 elements remain; the same SWAR algorithm in registers.  */

.Ltail:
        testq   %r8, %r8
        jz      .Ldone
        .p2align 4
.Ltail_loop:
        movq    (%r9), %rax

        movq    %rax, %rcx
        shrq    $1, %rcx
        movabs  $0x5555555555555555, %r11
        andq    %r11, %rcx
        subq    %rcx, %rax

        movq    %rax, %rcx
        shrq    $2, %rcx
        movabs  $0x3333333333333333, %r11
        andq    %r11, %rcx
        andq    %r11, %rax
        addq    %rcx, %rax

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        movabs  $0x0F0F0F0F0F0F0F0F, %r11
        andq    %r11, %rax

        movq    %rax, %rcx
        shrq    $8, %rcx
        addq    %rcx, %rax
        movq    %rax, %rcx
        shrq    $16, %rcx
        addq    %rcx, %rax
        movq    %rax, %rcx
        shrq    $32, %rcx
        addq    %rcx, %rax
        andq    $0x7F, %rax

        movq    %rax, (%r10)
        addq    $8, %r9
        addq    $8, %r10
        decq    %r8
        jnz     .Ltail_loop

.Ldone:
        ret

        .size   popcount, .-popcount

        /* 32-byte constants (the low 16 bytes are reused by the SSE2 path) */
        .section .rodata
        .p2align 5
LC55:
        .quad   0x5555555555555555
        .quad   0x5555555555555555
        .quad   0x5555555555555555
        .quad   0x5555555555555555
LC33:
        .quad   0x3333333333333333
        .quad   0x3333333333333333
        .quad   0x3333333333333333
        .quad   0x3333333333333333
LC0F:
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F

        .section .note.GNU-stack,"",@progbits
