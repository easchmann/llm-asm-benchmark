/*
 *  void popcount(long n, const unsigned long *a, long *counts);
 *
 *  System V AMD64 ABI:  rdi = n, rsi = a, rdx = counts
 *
 *  Counting algorithm for one 64-bit word x (SWAR / Hacker's Delight):
 *      x = x - ((x >> 1) & 0x5555555555555555);   // popcount of each 2-bit group
 *      x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333);  // 4-bit groups
 *      x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F;   // one count per byte, 0..8
 *      count = sum of the 8 bytes of x
 *
 *  The AVX2 path applies exactly the same algorithm to 4 qwords at once using
 *  256-bit shifts/masks (no shuffle tables, so no operand-order pitfalls) and
 *  finishes each set of four with VPSADBW against zero, which sums the eight
 *  bytes of every qword and writes the sum into the low word of that qword --
 *  which is already the layout wanted for counts[] (64-bit slots).
 *
 *  A purely scalar tail (and the whole function on non-AVX2 CPUs) uses the
 *  classic IMUL/shift byte sum.  No external functions are called.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .align  16
popcount:
        pushq   %rbx
        pushq   %rdx                    /* counts survives the CPUID calls */

        /* ---- AVX2 available and YMM state enabled by the OS? ---- */
        xorl    %eax, %eax
        cpuid                           /* EAX = max basic leaf        */
        cmpl    $7, %eax
        jb      .Lscalar
        movl    $1, %eax
        cpuid
        movl    %ecx, %ebx
        andl    $0x18000000, %ebx       /* ECX.27 OSXSAVE | ECX.28 AVX */
        cmpl    $0x18000000, %ebx
        jne     .Lscalar
        xorl    %ecx, %ecx
        .byte   0x0f, 0x01, 0xd0        /* xgetbv -> edx:eax = XCR0    */
        andl    $0x6, %eax              /* XMM state + YMM state       */
        cmpl    $0x6, %eax
        jne     .Lscalar
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* EBX.5 = AVX2                */
        je      .Lscalar

        popq    %rdx
        popq    %rbx

        /* ------------------------- AVX2 path ------------------------- */
        cmpq    $4, %rdi
        jb      .Lsloop                 /* 1..3 elements: scalar only  */

        movq    %rdi, %rcx
        andq    $3, %rdi                /* n & 3   -> scalar tail      */
        shrq    $2, %rcx                /* n >> 2  -> blocks of 4 qwords */
        movq    %rdi, %r8               /* save tail length            */

        vmovdqa .Lm55(%rip), %ymm8
        vmovdqa .Lm33(%rip), %ymm9
        vmovdqa .Lm0f(%rip), %ymm10
        vpxor   %ymm11, %ymm11, %ymm11  /* zero, used by vpsadbw       */

        .align  16
.Lvloop:
        vmovdqu (%rsi), %ymm0           /* 4 unsigned longs            */

        /* 2-bit popcounts */
        vpand   %ymm8, %ymm0, %ymm1
        vpsrlq  $1, %ymm0, %ymm2
        vpand   %ymm8, %ymm2, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1

        /* 4-bit popcounts */
        vpand   %ymm9, %ymm1, %ymm2
        vpsrlq  $2, %ymm1, %ymm3
        vpand   %ymm9, %ymm3, %ymm3
        vpaddq  %ymm3, %ymm2, %ymm2

        /* one count per byte (0..8) */
        vpsrlq  $4, %ymm2, %ymm3
        vpaddq  %ymm3, %ymm2, %ymm2
        vpand   %ymm10, %ymm2, %ymm2

        /* sum the 8 bytes of each quarantine -> one 64-bit count per qword */
        vpsadbw %ymm11, %ymm2, %ymm2
        vmovdqu %ymm2, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvloop

        vzeroupper
        movq    %r8, %rdi               /* remaining 0..3 elements     */
        jmp     .Lsloop

        /* ------------------------ scalar path ------------------------ */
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
        movq    (%rsi), %rcx            /* x                            */
        movq    %rcx, %rax
        shrq    $1, %rax
        andq    %r8, %rax
        subq    %rax, %rcx              /* 2-bit popcounts              */
        movq    %rcx, %rax
        shrq    $2, %rax
        andq    %r9, %rax
        andq    %r9, %rcx
        addq    %rax, %rcx              /* 4-bit popcounts              */
        movq    %rcx, %rax
        shrq    $4, %rax
        addq    %rax, %rcx
        andq    %r10, %rcx              /* one count per byte           */
        imulq   %r11, %rcx              /* sum the 8 bytes              */
        shrq    $56, %rcx
        movq    %rcx, (%rdx)            /* counts[i]                    */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lsbody

.Ldone:
        ret
        .size   popcount, .-popcount

        .section .rodata
        .align  32
.Lm55:
        .quad 0x5555555555555555
        .quad 0x5555555555555555
        .quad 0x5555555555555555
        .quad 0x5555555555555555
.Lm33:
        .quad 0x3333333333333333
        .quad 0x3333333333333333
        .quad 0x3333333333333333
        .quad 0x3333333333333333
.Lm0f:
        .quad 0x0F0F0F0F0F0F0F0F
        .quad 0x0F0F0F0F0F0F0F0F
        .quad 0x0F0F0F0F0F0F0F0F
        .quad 0x0F0F0F0F0F0F0F0F
