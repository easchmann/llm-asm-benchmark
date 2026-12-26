/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:   n -> %rdi,  a -> %xmm0 (low double),  x -> %rsi
 * x is used both as input and output; the function computes
 *     for (i = 0; i < n; i++) x[i] = a * x[i];
 * (x is modified in place, n >= 1 is assumed but n <= 0 is handled)
 *
 * GNU as, AT&T syntax, x86-64 Linux.  No calls to other functions.
 *
 * Implementation: 256-bit AVX vector loop (2 unrolled loads/stores, then one
 * single-vector chunk, then a scalar tail).  A CPU/OS feature probe (CPUID +
 * XGETBV) picks between the AVX path and a 128-bit SSE2 fallback, so the code
 * runs on any x86-64 machine without ever executing an unsupported opcode.
 */

        .text
        .p2align 4,,15
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi              /* n <= 0 -> nothing to do */
        jle     .Lret

        movl    .Limpl(%rip), %r10d     /* cached implementation selector */
        testl   %r10d, %r10d
        jne     .Ldispatch

        /* ---- one-time feature detection (CPU has AVX, OS saves YMM) ---- */
        pushq   %rbx                    /* CPUID clobbers EBX */
        movl    $1, %r10d               /* 1 = SSE2 only */
        movl    $1, %eax
        cpuid
        movl    %ecx, %eax
        andl    $0x18000000, %eax       /* ECX.27 OSXSAVE | ECX.28 AVX */
        cmpl    $0x18000000, %eax
        jne     .Lprobe_store
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                /* XCR0.1 XMM + XCR0.2 YMM state */
        cmpl    $6, %eax
        jne     .Lprobe_store
        movl    $2, %r10d               /* 2 = AVX available */
.Lprobe_store:
        movl    %r10d, .Limpl(%rip)
        popq    %rbx

.Ldispatch:
        cmpl    $1, %r10d
        je      .Lsse2

        /* =========================== AVX path =========================== */
.Lavx:
        vmovddup        %xmm0, %xmm1            /* xmm1 = (a,a) */
        vinsertf128     $1, %xmm1, %ymm1, %ymm1 /* ymm1 = (a,a,a,a) */

        movq    %rdi, %rcx
        shrq    $3, %rcx                /* rcx = n / 8 */
        jz      .Lavx4
        .p2align 4
.Lavx8:                                 /* 8 doubles per iteration */
        vmulpd  (%rsi), %ymm1, %ymm2
        vmulpd  32(%rsi), %ymm1, %ymm3
        vmovupd %ymm2, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        addq    $64, %rsi
        decq    %rcx
        jnz     .Lavx8
.Lavx4:
        testq   $4, %rdi                /* at least 4 elements left? */
        jz      .Lavxtail
        vmulpd  (%rsi), %ymm1, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
.Lavxtail:                              /* remaining = n & 3 */
        andq    $3, %rdi
        jz      .Lavx_done
.Lavxtail_loop:
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lavxtail_loop
.Lavx_done:
        vzeroupper                      /* avoid AVX/SSE transition penalties */
        ret

        /* =========================== SSE2 path ========================== */
        .p2align 4
.Lsse2:
        movapd  %xmm0, %xmm1
        unpcklpd %xmm0, %xmm1           /* xmm1 = (a,a) */
        movq    %rdi, %rcx
        shrq    $1, %rcx                /* rcx = n / 2 */
        jz      .Lsse2tail
        .p2align 4
.Lsse2_loop:                            /* 2 doubles per iteration */
        movupd  (%rsi), %xmm2
        mulpd   %xmm1, %xmm2
        movupd  %xmm2, (%rsi)
        addq    $16, %rsi
        decq    %rcx
        jnz     .Lsse2_loop
.Lsse2tail:
        testb   $1, %dil                /* one element left? */
        jz      .Lret
        movsd   (%rsi), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, (%rsi)
.Lret:
        ret
        .size   scal, .-scal

        .data
        .align  4
.Limpl:                                 /* 0 = unknown, 1 = SSE2, 2 = AVX */
        .long   0

        .section .note.GNU-stack,"",@progbits
