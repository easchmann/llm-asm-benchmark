/*
 * axpy(long n, double a, const double *x, double *y)
 *
 *   for (i = 0; i < n; i++)  y[i] += a * x[i];
 *
 * System V AMD64 ABI:
 *   rdi = n   (long)
 *   xmm0 = a  (double)
 *   rsi = x   (const double *)
 *   rdx = y   (double *)
 *
 * x and y are disjoint; both have n >= 1 elements.  All registers used are
 * call-clobbered, so no stack frame is needed.  The hot loop uses AVX
 * (4 doubles/lane).  A CPUID/XGETBV check falls back to a pure SSE2 loop
 * (2 doubles/iteration) if AVX or the OS YMM state is unavailable.
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        testq   %rdi, %rdi
        jle     .Lret                   /* nothing to do (n <= 0) */

        /* ---- feature detection: CPUID.1:ECX bit27 (OSXSAVE) & bit28 (AVX) ---- */
        pushq   %rbx                    /* rbx is callee-saved, cpuid clobbers it */
        movq    %rdx, %r9               /* stash y: cpuid destroys rdx */
        xorl    %ecx, %ecx
        movl    $1, %eax
        cpuid
        movq    %r9, %rdx
        popq    %rbx
        movl    %ecx, %r8d
        testl   $0x18000000, %r8d       /* OSXSAVE + AVX must both be present */
        jz      .Lsse2
        xorl    %ecx, %ecx
        movq    %rdx, %r9
        xgetbv                          /* XCR0 -> edx:eax */
        movq    %r9, %rdx
        andl    $6, %eax
        cmpl    $6, %eax                /* XMM (bit1) and YMM (bit2) state enabled */
        jne     .Lsse2

        /* ================= AVX path: 4 doubles per iteration ================= */
        vbroadcastsd %xmm0, %ymm8       /* ymm8 = [ a a a a ] */
        movq    %rdi, %rcx
        andq    $3, %rdi                /* rdi = n & 3  (tail element count) */
        shrq    $2, %rcx                /* rcx = n >> 2 (main loop count) */
        jz      .Ltail

        .p2align 4
.Lloop:
        vmovupd (%rsi), %ymm0           /* x[i .. i+3]  (possible split load) */
        vmovupd (%rdx), %ymm1           /* y[i .. i+3] */
        vmulpd  %ymm8, %ymm0, %ymm0     /* a * x */
        vaddpd  %ymm0, %ymm1, %ymm1     /* y + a*x */
        vmovupd %ymm1, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lloop

.Ltail:
        cmpq    $2, %rdi
        jl      .Ltail1
        vmovupd (%rsi), %xmm0
        vmovupd (%rdx), %xmm1
        vmulpd  %xmm8, %xmm0, %xmm0     /* xmm8[127:0] = [a a] */
        vaddpd  %xmm0, %xmm1, %xmm1
        vmovupd %xmm1, (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rdi

.Ltail1:
        testq   %rdi, %rdi
        je      .Lavx_ret
.Lloop1:                                /* scalar mop-up: 0 or 1 element */
        vmovsd  (%rsi), %xmm0
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm8, %xmm0, %xmm0     /* xmm8[63:0] = a */
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Lloop1

.Lavx_ret:
        vzeroupper                      /* cheap upper-bit clear for the caller */
.Lret:
        ret

        /* ================= SSE2 path: 2 doubles per iteration ================= */
        .p2align 4
.Lsse2:
        movapd  %xmm0, %xmm3
        unpcklpd %xmm3, %xmm3           /* xmm3 = [ a a ] */
        movq    %rdi, %rcx
        andq    $1, %rdi                /* rdi = n & 1 (tail) */
        shrq    $1, %rcx                /* rcx = n >> 1 */
        jz      .Ls_tail

        .p2align 4
.Ls_loop:
        movupd  (%rsi), %xmm0
        movupd  (%rdx), %xmm1
        mulpd   %xmm3, %xmm0            /* a * x */
        addpd   %xmm0, %xmm1            /* y + a*x */
        movupd  %xmm1, (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx
        decq    %rcx
        jne     .Ls_loop

.Ls_tail:
        testq   %rdi, %rdi
        je      .Lret2
        movsd   (%rsi), %xmm0
        mulsd   %xmm3, %xmm0
        movsd   (%rdx), %xmm1
        addsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdx)
.Lret2:
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
