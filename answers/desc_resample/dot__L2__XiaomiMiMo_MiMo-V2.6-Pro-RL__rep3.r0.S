/* ------------------------------------------------------------
 *  double dot(long n, const double *x, const double *y);
 *
 *  SysV AMD64 ABI :  n -> %rdi,  x -> %rsi,  y -> %rdx,  result -> %xmm0
 *  Returns  sum_{i=0..n-1} x[i] * y[i]   (n >= 1)
 *
 *  Fast path : AVX2 / AVX  (8 doubles per iteration, two accumulators)
 *  Safe path : SSE2        (4 doubles per iteration, two accumulators)
 *
 *  A short CPUID/XGETBV probe selects the AVX2 path only when the CPU
 *  *and* the OS support the 256-bit ymm state; otherwise the SSE2 path
 *  runs, so the routine works on every x86-64 machine.
 *  No other function is called.
 * ------------------------------------------------------------ */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        movq    %rdx, %r10              /* keep y safe across CPUID */
        pushq   %rbx                    /* CPUID clobbers %ebx (callee-saved) */

        /* ---- probe: CPUID.7:EBX.AVX2 + OSXSAVE + OS ymm state ---- */
        xorl    %eax, %eax
        cpuid                           /* max basic leaf -> %eax */
        cmpl    $7, %eax
        jb      .Lsse2
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x08000000, %ecx       /* OSXSAVE */
        jz      .Lsse2
        xorl    %ecx, %ecx
        xgetbv                          /* XCR0 -> %edx:%eax */
        andl    $0x06, %eax             /* XMM(1) | YMM(2) enabled by OS */
        cmpl    $0x06, %eax
        jne     .Lsse2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* AVX2 */
        jz      .Lsse2

/* --------------------------------------------------------------
 *  AVX2 / AVX path: 8 elements per iteration
 * -------------------------------------------------------------- */
        movq    %r10, %rdx              /* y */
        vpxor   %ymm0, %ymm0, %ymm0     /* sum A : 4 doubles */
        vpxor   %ymm1, %ymm1, %ymm1     /* sum B : 4 doubles */
        cmpq    $8, %rdi
        jl      .Lavx_fold
        .p2align 4
.Lavx_loop:
        vmovupd (%rsi), %ymm2           /* x[i .. i+3]   (unaligned-safe) */
        vmovupd (%rdx), %ymm3           /* y[i .. i+3] */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm4         /* x[i+4 .. i+7] */
        vmovupd 32(%rdx), %ymm5         /* y[i+4 .. i+7] */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lavx_loop
.Lavx_fold:
        vaddpd  %ymm1, %ymm0, %ymm0     /* harmless if the loop was skipped */

.Lavx_t4:
        cmpq    $4, %rdi
        jl      .Lavx_red
        vmovupd (%rsi), %ymm2           /* 4 more elements */
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi

.Lavx_red:
        /* horizontal reduction of the 4 accumulated lanes */
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = [a2, a3] */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [a0+a2, a1+a3, ., .] */
        vshufpd $1, %xmm0, %xmm0, %xmm1 /* xmm1[0] = a1+a3 */
        vaddsd  %xmm1, %xmm0, %xmm0     /* total of all lanes */

        /* 0..3 elements left -> scalar tail */
        cmpq    $2, %rdi
        jl      .Lavx_s1
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  8(%rsi), %xmm2
        vmovsd  8(%rdx), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rdi
.Lavx_s1:
        cmpq    $1, %rdi
        jl      .Lavx_done
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
.Lavx_done:
        vzeroupper                      /* avoid AVX->SSE transition penalties */
        jmp     .Lret

/* --------------------------------------------------------------
 *  SSE2 fallback: 4 elements per iteration
 * -------------------------------------------------------------- */
.Lsse2:
        movq    %r10, %rdx
        xorpd   %xmm0, %xmm0            /* sum A */
        xorpd   %xmm1, %xmm1            /* sum B */
        cmpq    $4, %rdi
        jl      .Lsse2_fold
        .p2align 4
.Lsse2_loop:
        movupd  (%rsi), %xmm2
        movupd  (%rdx), %xmm3
        mulpd   %xmm2, %xmm3
        addpd   %xmm3, %xmm0
        movupd  16(%rsi), %xmm2
        movupd  16(%rdx), %xmm3
        mulpd   %xmm2, %xmm3
        addpd   %xmm3, %xmm1
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jge     .Lsse2_loop
.Lsse2_fold:
        addpd   %xmm1, %xmm0

.Lsse2_t2:
        cmpq    $2, %rdi
        jl      .Lsse2_s1
        movupd  (%rsi), %xmm2
        movupd  (%rdx), %xmm3
        mulpd   %xmm2, %xmm3
        addpd   %xmm3, %xmm0
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rdi
.Lsse2_s1:
        cmpq    $1, %rdi
        jl      .Lsse2_done
        movsd   (%rsi), %xmm2
        movsd   (%rdx), %xmm3
        mulsd   %xmm2, %xmm3
        addsd   %xmm3, %xmm0
.Lsse2_done:
        movhlps %xmm0, %xmm1            /* xmm1[0] = xmm0[1] */
        addsd   %xmm1, %xmm0            /* xmm0 = dot product */

.Lret:
        popq    %rbx
        ret

        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
