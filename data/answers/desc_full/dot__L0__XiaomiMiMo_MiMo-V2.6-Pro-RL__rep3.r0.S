/*
 * double dot(long n, const double *x, const double *y)
 *
 *   System V AMD64 ABI:  n -> rdi,  x -> rsi,  y -> rdx,  result -> xmm0
 *
 * Kernel (chosen at run time with CPUID / XGETBV, so the binary also runs
 * on machines without AVX2):
 *
 *   - AVX2 : 16 elements / iteration, 4 YMM accumulators (256-bit)
 *   - SSE2 :  8 elements / iteration, 4 XMM accumulators (128-bit)
 *
 * A scalar tail cleans up the remaining elements (< 4 or < 2).
 * Unaligned loads are used everywhere, so alignment of x and y is free.
 * No function is called.  No AVX-512 is used.  SSE2 only is guaranteed on
 * x86-64, which is why the AVX2 path is guarded by feature detection.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        pushq   %rbx                    /* CPUID destroys rbx (callee saved) */
        movq    %rdx, %r10              /* y must survive CPUID */

        /* ---- AVX2 available and OS saves YMM state? ---------------- */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid                           /* leaf 1: feature flags        */
        andl    $0x18000000, %ecx       /* OSXSAVE (1<<27) | AVX (1<<28) */
        cmpl    $0x18000000, %ecx
        jne     .Lsse2

        xorl    %ecx, %ecx
        xgetbv                          /* XCR0 */
        andl    $0x6, %eax              /* XMM (1<<1) | YMM (1<<2) state  */
        cmpl    $0x6, %eax
        jne     .Lsse2

        xorl    %eax, %eax
        cpuid                           /* eax = max basic leaf */
        cmpl    $7, %eax
        jb      .Lsse2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid                           /* leaf 7, subleaf 0 */
        testl   $0x20, %ebx             /* AVX2 (1<<5) */
        jz      .Lsse2

        /* ============================ AVX2 kernel =================== */
        movq    %r10, %rdx              /* y */
        movq    %rdi, %rcx              /* rcx = elements still left */

        vxorpd  %ymm4, %ymm4, %ymm4     /* 4 accumulators, 4 lanes each */
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        cmpq    $16, %rcx
        jl      .Lavx4
        .p2align 4
.Lavx16:
        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm1
        vmovupd 64(%rsi), %ymm2
        vmovupd 96(%rsi), %ymm3
        vmulpd  (%rdx), %ymm0, %ymm0
        vmulpd  32(%rdx), %ymm1, %ymm1
        vmulpd  64(%rdx), %ymm2, %ymm2
        vmulpd  96(%rdx), %ymm3, %ymm3
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm3, %ymm7, %ymm7
        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rcx
        cmpq    $16, %rcx
        jge     .Lavx16

        .p2align 4
.Lavx4:
        cmpq    $4, %rcx
        jl      .LavxReduce
        vmovupd (%rsi), %ymm0
        vmulpd  (%rdx), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        jmp     .Lavx4

.LavxReduce:                            /* 16 partial sums -> 1        */
        vextractf128 $1, %ymm4, %xmm0
        vextractf128 $1, %ymm5, %xmm1
        vextractf128 $1, %ymm6, %xmm2
        vextractf128 $1, %ymm7, %xmm3
        vaddpd  %xmm0, %xmm4, %xmm4
        vaddpd  %xmm1, %xmm5, %xmm5
        vaddpd  %xmm2, %xmm6, %xmm6
        vaddpd  %xmm3, %xmm7, %xmm7
        vaddpd  %xmm5, %xmm4, %xmm4
        vaddpd  %xmm7, %xmm6, %xmm6
        vaddpd  %xmm6, %xmm4, %xmm4     /* 2 lanes left */
        vunpckhpd %xmm4, %xmm4, %xmm1   /* high double -> low lane     */
        vaddsd  %xmm1, %xmm4, %xmm9     /* vector part of the sum      */
        vzeroupper                      /* no AVX/SSE transition stall */
        jmp     .Ltail

        /* ============================ SSE2 kernel =================== */
        .p2align 4
.Lsse2:
        movq    %r10, %rdx              /* y */
        movq    %rdi, %rcx              /* rcx = elements still left   */

        xorpd   %xmm4, %xmm4
        xorpd   %xmm5, %xmm5
        xorpd   %xmm6, %xmm6
        xorpd   %xmm7, %xmm7

        cmpq    $8, %rcx
        jl      .Lsse2v2
        .p2align 4
.Lsse8:
        movupd  (%rsi), %xmm0
        movupd  16(%rsi), %xmm1
        movupd  32(%rsi), %xmm2
        movupd  48(%rsi), %xmm3
        mulpd   (%rdx), %xmm0
        mulpd   16(%rdx), %xmm1
        mulpd   32(%rdx), %xmm2
        mulpd   48(%rdx), %xmm3
        addpd   %xmm0, %xmm4
        addpd   %xmm1, %xmm5
        addpd   %xmm2, %xmm6
        addpd   %xmm3, %xmm7
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jge     .Lsse8

        .p2align 4
.Lsse2v2:
        cmpq    $2, %rcx
        jl      .LsseReduce
        movupd  (%rsi), %xmm0
        mulpd   (%rdx), %xmm0
        addpd   %xmm0, %xmm4
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rcx
        jmp     .Lsse2v2

.LsseReduce:                            /* 8 partial sums -> 1         */
        addpd   %xmm5, %xmm4
        addpd   %xmm6, %xmm4
        addpd   %xmm7, %xmm4            /* 2 lanes left */
        movapd  %xmm4, %xmm1
        unpckhpd %xmm1, %xmm1           /* high double -> low lane     */
        addsd   %xmm1, %xmm4
        movapd  %xmm4, %xmm9            /* vector part of the sum      */

        /* ---- scalar tail: last < 4 (AVX) / < 2 (SSE2) elements ----- */
.Ltail:
        xorpd   %xmm0, %xmm0            /* tail part of the sum        */
.LtailLoop:
        testq   %rcx, %rcx
        jle     .Ldone
        movsd   (%rsi), %xmm1
        mulsd   (%rdx), %xmm1
        addsd   %xmm1, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jmp     .LtailLoop

.Ldone:
        addsd   %xmm9, %xmm0            /* result in xmm0 */
        popq    %rbx
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
