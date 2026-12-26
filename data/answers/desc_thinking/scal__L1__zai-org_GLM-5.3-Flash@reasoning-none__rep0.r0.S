/*
 * void scal(long n, double a, double *x)
 *
 *   for (i = 0; i < n; i++) x[i] = a * x[i];   (in place)
 *
 * System V AMD64 ABI (Linux):
 *   %rdi  = n        (long)
 *   %xmm0 = a        (double)
 *   %rsi  = x        (double *)
 *
 * Strategy: broadcast `a` into one register, then process the array with
 * packed double multiplies.  If CPU and OS support AVX, a 256-bit vector
 * loop is used; otherwise this falls back to a baseline SSE2 loop, which
 * is available on every x86-64 CPU.  AVX support is detected with
 * CPUID.1:ECX[28] (AVX) + CPUID.1:ECX[27] (OSXSAVE) + XGETBV (XCR0[2:1])
 * before any AVX instruction is executed.  Remainders are handled with
 * progressively narrower vector operations and a final scalar multiply.
 * No function calls are made.
 */

        .section .text
        .p2align 4
        .globl scal
        .type  scal, @function

scal:
        pushq   %rbx                    /* cpuid below clobbers %rbx */

        testq   %rdi, %rdi              /* n <= 0 -> nothing to do */
        jle     .Ldone

        /* ---------- check for AVX + OS saving of YMM state ------------- */
        movl    $1, %eax                /* CPUID leaf 1 */
        cpuid
        andl    $0x18000000, %ecx       /* OSXSAVE (bit 27) | AVX (bit 28) */
        cmpl    $0x18000000, %ecx
        jne     .Lsse_setup

        xorl    %ecx, %ecx              /* XCR0 index in %ecx */
        xgetbv                          /* edx:eax = XCR0 */
        andl    $0x6, %eax              /* XMM (bit 1) | YMM (bit 2) enabled */
        cmpl    $0x6, %eax
        jne     .Lsse_setup

        /* ================== AVX path (4 doubles per ymm) =============== */
        movq    %rdi, %rax
        movq    %rsi, %r9               /* current element pointer */
        leaq    (%rsi,%rax,8), %r10     /* one past the last element */
        andq    $-16, %rax              /* floor(n/16)*16 */
        leaq    (%r9,%rax,8), %r8       /* end of the 16-block region */

        vbroadcastsd %xmm0, %ymm4       /* ymm4 = {a,a,a,a} (low xmm = {a,a}) */

        cmpq    %r8, %r9
        jae     .Lavx_tail

.Lavx_loop16:                           /* main loop: 16 doubles / iteration */
        vmovupd  ( %r9), %ymm0
        vmovupd 32(%r9), %ymm1
        vmovupd 64(%r9), %ymm2
        vmovupd 96(%r9), %ymm3
        vmulpd   %ymm4, %ymm0, %ymm0
        vmulpd   %ymm4, %ymm1, %ymm1
        vmulpd   %ymm4, %ymm2, %ymm2
        vmulpd   %ymm4, %ymm3, %ymm3
        vmovupd  %ymm0,  ( %r9)
        vmovupd  %ymm1, 32(%r9)
        vmovupd  %ymm2, 64(%r9)
        vmovupd  %ymm3, 96(%r9)
        addq     $128, %r9
        cmpq     %r8, %r9
        jb       .Lavx_loop16

.Lavx_tail:                             /* remainder: 4 doubles at a time */
        movq    %r10, %rax
        subq    %r9,  %rax
        cmpq    $32, %rax
        jb      .Lavx_tail2
        vmovupd (%r9), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        addq    $32, %r9
        jmp     .Lavx_tail

.Lavx_tail2:                            /* remainder: 2 doubles at a time */
        movq    %r10, %rax
        subq    %r9,  %rax
        cmpq    $16, %rax
        jb      .Lavx_scalar
        vmovupd (%r9), %xmm0
        vmulpd  %xmm4, %xmm0, %xmm0
        vmovupd %xmm0, (%r9)
        addq    $16, %r9
        jmp     .Lavx_tail2

.Lavx_scalar:                           /* possible final odd element */
        cmpq    %r10, %r9
        jae     .Lavx_exit
        vmovsd  (%r9), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
.Lavx_exit:
        vzeroupper
        jmp     .Ldone

        /* ================== SSE2 path (2 doubles per xmm) ============== */
.Lsse_setup:
        movq    %rdi, %rax
        movq    %rsi, %r9
        leaq    (%rsi,%rax,8), %r10     /* one past the last element */
        andq    $-8, %rax               /* floor(n/8)*8 */
        leaq    (%r9,%rax,8), %r8       /* end of the 8-block region */

        unpcklpd %xmm0, %xmm0           /* xmm0 = {a,a} */
        movapd   %xmm0, %xmm7           /* keep multiplier across main loop */

        cmpq    %r8, %r9
        jae     .Lsse_tail

.Lsse_loop8:                            /* main loop: 8 doubles / iteration */
        movupd  ( %r9), %xmm0
        movupd 16(%r9), %xmm1
        movupd 32(%r9), %xmm2
        movupd 48(%r9), %xmm3
        mulpd   %xmm7, %xmm0
        mulpd   %xmm7, %xmm1
        mulpd   %xmm7, %xmm2
        mulpd   %xmm7, %xmm3
        movupd  %xmm0,  ( %r9)
        movupd  %xmm1, 16(%r9)
        movupd  %xmm2, 32(%r9)
        movupd  %xmm3, 48(%r9)
        addq    $64, %r9
        cmpq    %r8, %r9
        jb      .Lsse_loop8

.Lsse_tail:                             /* remainder: 2 doubles at a time */
        movq    %r10, %rax
        subq    %r9,  %rax
        cmpq    $16, %rax
        jb      .Lsse_scalar
        movupd  (%r9), %xmm0
        mulpd   %xmm7, %xmm0
        movupd  %xmm0, (%r9)
        addq    $16, %r9
        jmp     .Lsse_tail

.Lsse_scalar:                           /* possible final odd element */
        cmpq    %r10, %r9
        jae     .Ldone
        movsd   (%r9), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, (%r9)

.Ldone:
        popq    %rbx
        ret

        .size scal, .-scal
