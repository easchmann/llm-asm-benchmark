/*
 *   void scal(long n, double a, double *x);
 *
 *   System V AMD64:   rdi = n,  xmm0 = a,  rdx = x
 *
 *   Computes, in place:  for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 *   Main loop processes 16 doubles per iteration with 256-bit packed
 *   double multiplies (AVX).  A cached CPUID/XGETBV probe picks the AVX
 *   path; an SSE2-only path is used otherwise, so the routine runs on
 *   every x86-64 processor.
 */

        .text
        .globl  scal
        .type   scal, @function

        .p2align 4
scal:
        endbr64

        testq   %rdi, %rdi              /* n <= 0 : nothing to do       */
        jle     .Lret

        movzbl  .Lavx_ok(%rip), %eax    /* 0 unknown, 1 AVX, 2 SSE2-only */
        testl   %eax, %eax
        jne     .Ldispatch

        /* ---------------- one-time ISA probe ------------------------- */
        pushq   %rbx                    /* cpuid clobbers rbx           */
        pushq   %rdx                    /* cpuid/xgetbv clobber rdx (x) */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid                           /* ECX = leaf 1 feature flags   */
        andl    $0x18000000, %ecx       /* bit 27 OSXSAVE | bit 28 AVX  */
        cmpl    $0x18000000, %ecx
        jne     .Lprobe_no
        xorl    %ecx, %ecx
        xgetbv                          /* EAX = XCR0[31:0] (XSAVE in     */
        andl    $6, %eax                /*   place: OSXSAVE was set)      */
        cmpl    $6, %eax                /* OS saves XMM(1) and YMM(2)     */
        je      .Lprobe_yes
.Lprobe_no:
        movb    $2, .Lavx_ok(%rip)
        movl    $2, %eax
        jmp     .Lprobe_done
.Lprobe_yes:
        movb    $1, .Lavx_ok(%rip)
        movl    $1, %eax
.Lprobe_done:
        popq    %rdx
        popq    %rbx

.Ldispatch:
        cmpl    $1, %eax
        je      .Lavx

        /* ====================== SSE2 path (2 wide) =================== */
.Lsse:
        unpcklpd        %xmm0, %xmm0            /* xmm0 = (a, a)       */

        movq    %rdi, %rcx
        shrq    $3, %rcx                        /* full 8-element blocks */
        jz      .Lsse_pairs
        .p2align 4
.Lsse_block:
        movupd  (%rdx), %xmm1
        movupd  16(%rdx), %xmm2
        movupd  32(%rdx), %xmm3
        movupd  48(%rdx), %xmm4
        mulpd   %xmm0, %xmm1
        mulpd   %xmm0, %xmm2
        mulpd   %xmm0, %xmm3
        mulpd   %xmm0, %xmm4
        movupd  %xmm1, (%rdx)
        movupd  %xmm2, 16(%rdx)
        movupd  %xmm3, 32(%rdx)
        movupd  %xmm4, 48(%rdx)
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lsse_block

.Lsse_pairs:
        movq    %rdi, %rcx
        andq    $7, %rcx                        /* n % 8               */
        shrq    $1, %rcx                        /* complete pairs left  */
        jz      .Lsse_single
        .p2align 4
.Lsse_pair:
        movupd  (%rdx), %xmm1
        mulpd   %xmm0, %xmm1
        movupd  %xmm1, (%rdx)
        addq    $16, %rdx
        decq    %rcx
        jnz     .Lsse_pair

.Lsse_single:
        testq   $1, %rdi                        /* odd n -> one left    */
        jz      .Lret
        movsd   (%rdx), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdx)
        jmp     .Lret

        /* ====================== AVX path (4 wide) ==================== */
        .p2align 4
.Lavx:
        vmovddup        %xmm0, %xmm0            /* xmm0 = (a, a)       */
        vinsertf128     $1, %xmm0, %ymm0, %ymm0 /* ymm0 = (a,a,a,a)    */

        movq    %rdi, %rcx
        shrq    $4, %rcx                        /* full 16-element blocks */
        jz      .Lavx_quads
        .p2align 4
.Lavx_block:
        vmovupd (%rdx), %ymm1
        vmovupd 32(%rdx), %ymm2
        vmovupd 64(%rdx), %ymm3
        vmovupd 96(%rdx), %ymm4
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm1, (%rdx)
        vmovupd %ymm2, 32(%rdx)
        vmovupd %ymm3, 64(%rdx)
        vmovupd %ymm4, 96(%rdx)
        addq    $128, %rdx
        decq    %rcx
        jnz     .Lavx_block

.Lavx_quads:
        movq    %rdi, %rcx
        andq    $15, %rcx                       /* n % 16             */
        shrq    $2, %rcx                        /* complete quads left */
        jz      .Lavx_pair
        .p2align 4
.Lavx_quad:
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lavx_quad

.Lavx_pair:
        testq   $2, %rdi                        /* n & 2 -> two left   */
        jz      .Lavx_single
        vmovupd (%rdx), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1
        vmovupd %xmm1, (%rdx)
        addq    $16, %rdx

.Lavx_single:
        testq   $1, %rdi                        /* n & 1 -> one left   */
        jz      .Lavx_done
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)

.Lavx_done:
        vzeroupper

.Lret:
        ret

        .size   scal, .-scal

        /* cached probe result: 0 = unknown, 1 = AVX available, 2 = SSE2 only */
        .section        .bss
        .p2align 2
.Lavx_ok:
        .zero   1

        .section        .note.GNU-stack, "", @progbits
