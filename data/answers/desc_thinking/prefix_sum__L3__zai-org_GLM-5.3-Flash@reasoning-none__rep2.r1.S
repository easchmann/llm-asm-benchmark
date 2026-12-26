/* call-id: 636370 */
/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 ABI (Linux):
 *   %rdi = n   (number of elements, n >= 1)
 *   %rsi = a   (input,  n * 8 bytes)
 *   %rdx = out (output, n * 8 bytes, does not overlap a)
 *
 * Computes out[i] = a[0] + ... + a[i] (64-bit wrapping adds).
 *
 * IMPORTANT FIX vs previous version: CPUID writes EDX, which zeroes the
 * upper half of RDX and therefore destroyed the `out` pointer, causing
 * SIGSEGV.  The `out` pointer is now stashed in %r9 before any CPUID and
 * restored into %rdx afterwards.
 *
 * Strategy:
 *   * A running total is kept broadcast in every 64-bit lane of a vector
 *     register (starts at 0).
 *   * Each block is prefix-scanned within its lanes (two log-steps with
 *     lane-masking blends), the running total is added to all lanes, the
 *     block is stored, and the last lane becomes the new running total.
 *   * If the CPU reports AVX2 with OS-enabled YMM state, blocks of 4
 *     int64 use ymm registers; otherwise an SSE2 loop handles 2 int64
 *     per iteration.  Remainders are finished with a scalar loop.
 *   * No calls, no stack frame (rbx is saved only around CPUID).
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        /*
         * Dispatch.  %rdx (out) is preserved across CPUID by parking it
         * in %r9 first (CPUID also clobbers rbx, which is saved here).
         */
        pushq   %rbx
        movq    %rdx, %r9               /* protect `out` from EDX clobber */
        movl    $0, %eax
        cpuid                           /* eax = highest standard leaf */
        cmpl    $7, %eax                /* leaf 7 available at all? */
        jb      .Lsse_setup
        movl    $1, %eax
        cpuid                           /* ecx bit27 = OSXSAVE, bit28 = AVX */
        andl    $0x18000000, %ecx
        cmpl    $0x18000000, %ecx
        jne     .Lsse_setup
        xorl    %ecx, %ecx
        xgetbv                          /* edx:eax = XCR0 */
        andl    $0x6, %eax              /* XMM (bit1) | YMM (bit2) enabled */
        cmpl    $0x6, %eax
        jne     .Lsse_setup
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid                           /* leaf 7, subleaf 0: ebx bit5 = AVX2 */
        testl   $0x20, %ebx
        je      .Lsse_setup
        popq    %rbx
        movq    %r9, %rdx               /* restore `out` */
        jmp     .Lavx2

.Lsse_setup:
        popq    %rbx
        movq    %r9, %rdx               /* restore `out` */
        jmp     .Lsse2

        /* ---------------- AVX2 fast path: 4 int64 per iteration -------- */
.Lavx2:
        vpxor   %ymm3, %ymm3, %ymm3     /* running total, broadcast everywhere */
        vpxor   %ymm2, %ymm2, %ymm2     /* zero vector for the blends */
        movq    %rdi, %rcx              /* number of complete 4-element blocks */
        shrq    $2, %rcx
        testq   %rcx, %rcx
        jz      .Lavx_tail

        .p2align 4
.Lavx_loop:
        /* load one block: ymm0 = [a0, a1, a2, a3] (lane 0 = lowest) */
        vmovdqu (%rsi), %ymm0

        /* scan step 1: each lane += element one position earlier */
        vpermq  $0x90, %ymm0, %ymm1     /* [a0, a0, a1, a2] */
        vpblendd $0x03, %ymm2, %ymm1, %ymm1 /* zero full lane 0 -> [0, a0, a1, a2] */
        vpaddq  %ymm1, %ymm0, %ymm0     /* [a0, a0+a1, a1+a2, a2+a3] */

        /* scan step 2: each lane += element two positions earlier */
        vpermq  $0x40, %ymm0, %ymm1     /* [s0, s0, s0, s1] */
        vpblendd $0x0f, %ymm2, %ymm1, %ymm1 /* zero lanes 0,1 -> [0, 0, s0, s1] */
        vpaddq  %ymm1, %ymm0, %ymm0     /* inclusive prefix of the block */

        /* add the running total to every lane and store */
        vpaddq  %ymm3, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx)

        /* new running total = last lane, broadcast */
        vpermq  $0xff, %ymm0, %ymm3

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lavx_loop

.Lavx_tail:
        vextracti128 $0, %ymm3, %xmm0   /* lane 0 of ymm3 now holds the total */
        vmovq   %xmm0, %r8              /* scalar copy of the running total */

        movq    %rdi, %rcx              /* leftover element count, 0..3 */
        andq    $3, %rcx
        jz      .Lavx_ret
.Lavx_tloop:
        movq    (%rsi), %rax
        addq    %rax, %r8
        movq    %r8, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lavx_tloop
.Lavx_ret:
        vzeroupper
        ret

        /* ---------------- SSE2 fallback: 2 int64 per iteration --------- */
.Lsse2:
        pxor    %xmm3, %xmm3            /* running total, broadcast everywhere */
        movq    %rdi, %rcx              /* number of complete 2-element blocks */
        shrq    $1, %rcx
        testq   %rcx, %rcx
        jz      .Lsse_tail

        .p2align 4
.Lsse_loop:
        movdqu  (%rsi), %xmm0           /* [a0, a1] */
        movdqa  %xmm0, %xmm1
        pslldq  $8, %xmm1               /* [0, a0] */
        paddq   %xmm1, %xmm0            /* [a0, a0+a1] */
        paddq   %xmm3, %xmm0            /* + running total in both lanes */
        movdqu  %xmm0, (%rdx)
        punpckhqdq %xmm0, %xmm0         /* broadcast new total (high lane) */
        movdqa  %xmm0, %xmm3
        addq    $16, %rsi
        addq    $16, %rdx
        decq    %rcx
        jnz     .Lsse_loop

.Lsse_tail:
        movq    %xmm3, %r8              /* scalar copy of the running total */

        movq    %rdi, %rcx              /* leftover element count, 0..1 */
        andq    $1, %rcx
        jz      .Lsse_ret
        movq    (%rsi), %rax
        addq    %rax, %r8
        movq    %r8, (%rdx)
.Lsse_ret:
        ret

        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
