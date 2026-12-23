/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 System V:  tsteps -> %rdi, n -> %rsi, A -> %rdx, B -> %rcx
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i <= n-2; i++)
 *         B[i] = (A[i-1] + A[i] + A[i+1]) * (1.0/3.0);
 *     for (i = 1; i <= n-2; i++)
 *         A[i] = (B[i-1] + B[i] + B[i+1]) * (1.0/3.0);
 * }
 *
 * Elements 0 and n-1 of both arrays are never written.
 *
 * The interior sweeps are vectorised with unaligned loads/stores:
 * AVX2 (4 doubles / iteration) when available, otherwise SSE2
 * (2 doubles / iteration).  AVX2 is selected only when CPUID reports
 * it and the OS saves the YMM state, so the code never traps illegally.
 * No external function is called at any point.
 *
 * The accumulation order (A[i-1] + A[i]) + A[i+1] is preserved, and the
 * division by 3 is done as a multiplication by the correctly rounded
 * constant 1/3 (0x3FD5555555555555).
 */


/* ------------------------------------------------------------------
 * SWEEP_AVX2 src, dst :  dst[i] = (src[i-1]+src[i]+src[i+1])/3, i=1..n-2
 *                        (writes only into the interior of dst)
 * ---------------------------------------------------------------- */
        .macro  SWEEP_AVX2 src, dst
        leaq    8(\src), %r8                 /* &src[1]               */
        leaq    8(\dst), %r9                 /* &dst[1]               */
        leaq    -8(\dst,%r13,8), %r10        /* &dst[n-1]  (end ptr)  */
        leaq    -32(%r10), %r11              /* last full chunk start */
        cmpq    %r11, %r9
        ja      .Lav_tail\@
        .p2align 4
.Lav_vec\@:
        vmovupd -8(%r8), %ymm0               /* src[i-1 .. i+2]       */
        vaddpd    (%r8), %ymm0, %ymm0        /* + src[i   .. i+3]     */
        vaddpd   8(%r8), %ymm0, %ymm0        /* + src[i+1 .. i+4]     */
        vmulpd   %ymm3, %ymm0, %ymm0         /* * (1/3)               */
        vmovupd  %ymm0, (%r9)
        addq    $32, %r8
        addq    $32, %r9
        cmpq    %r11, %r9
        jbe     .Lav_vec\@

.Lav_tail\@:
        cmpq    %r10, %r9
        jae     .Lav_end\@
        .p2align 4
.Lav_scal\@:
        movsd   -8(%r8), %xmm0
        addsd     (%r8), %xmm0
        addsd    8(%r8), %xmm0
        mulsd    %xmm4, %xmm0
        movsd    %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        cmpq    %r10, %r9
        jb      .Lav_scal\@
.Lav_end\@:
        .endm


/* ------------------------------------------------------------------
 * SWEEP_SSE2 src, dst :  same, but 2 doubles per vectorised iteration
 * ---------------------------------------------------------------- */
        .macro  SWEEP_SSE2 src, dst
        leaq    8(\src), %r8
        leaq    8(\dst), %r9
        leaq    -8(\dst,%r13,8), %r10
        leaq    -16(%r10), %r11
        cmpq    %r11, %r9
        ja      .Ls2_tail\@
        .p2align 4
.Ls2_vec\@:
        movupd  -8(%r8), %xmm0
        addpd     (%r8), %xmm0
        addpd    8(%r8), %xmm0
        mulpd   %xmm3, %xmm0
        movupd  %xmm0, (%r9)
        addq    $16, %r8
        addq    $16, %r9
        cmpq    %r11, %r9
        jbe     .Ls2_vec\@

.Ls2_tail\@:
        cmpq    %r10, %r9
        jae     .Ls2_end\@
        .p2align 4
.Ls2_scal\@:
        movsd   -8(%r8), %xmm0
        addsd     (%r8), %xmm0
        addsd    8(%r8), %xmm0
        mulsd   %xmm4, %xmm0
        movsd   %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        cmpq    %r10, %r9
        jb      .Ls2_scal\@
.Ls2_end\@:
        .endm


        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* tsteps                    */
        movq    %rsi, %r13              /* n                         */
        movq    %rdx, %r14              /* A                         */
        movq    %rcx, %r15              /* B                         */

        testq   %r12, %r12
        jle     .Lreturn
        cmpq    $3, %r13
        jl      .Lreturn

        /* ---- CPUID: AVX (28), OSXSAVE (27); leaf 7: AVX2 (5) ---- */
        xorl    %eax, %eax
        cpuid
        cmpl    $7, %eax
        jb      .Lsse2
        movl    $1, %eax
        cpuid
        movl    %ecx, %eax
        andl    $0x18000000, %eax
        cmpl    $0x18000000, %eax
        jne     .Lsse2
        xorl    %ecx, %ecx
        xgetbv                          /* XCR0 -> edx:eax           */
        andl    $6, %eax                /* XMM + YMM state enabled?  */
        cmpl    $6, %eax
        jne     .Lsse2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* AVX2 ?                    */
        jz      .Lsse2

        /* ---------------- AVX2 implementation ---------------- */
        vbroadcastsd .Lthird(%rip), %ymm3
        movsd   .Lthird(%rip), %xmm4

        .p2align 4
.Lloop_avx2:
        SWEEP_AVX2  %r14, %r15          /* B <- avg(A)               */
        SWEEP_AVX2  %r15, %r14          /* A <- avg(B)               */
        decq    %r12
        jnz     .Lloop_avx2
        jmp     .Lreturn

        /* ---------------- SSE2 implementation ---------------- */
        .p2align 4
.Lsse2:
        movapd  .Lthird(%rip), %xmm3
        movsd   .Lthird(%rip), %xmm4

        .p2align 4
.Lloop_sse2:
        SWEEP_SSE2  %r14, %r15
        SWEEP_SSE2  %r15, %r14
        decq    %r12
        jnz     .Lloop_sse2

.Lreturn:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d


        .section .rodata,"a",@progbits
        .balign 32
.Lthird:                                /* four copies of 1/3        */
        .quad   0x3FD5555555555555
        .quad   0x3FD5555555555555
        .quad   0x3FD5555555555555
        .quad   0x3FD5555555555555

        .section .note.GNU-stack,"",@progbits
