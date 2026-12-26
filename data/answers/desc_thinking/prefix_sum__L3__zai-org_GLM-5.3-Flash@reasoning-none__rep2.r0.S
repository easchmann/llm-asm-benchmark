/* call-id: 421466 */
/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 ABI (Linux):
 *   %rdi = n   (number of elements, n >= 1)
 *   %rsi = a   (input,  n * 8 bytes)
 *   %rdx = out (output, n * 8 bytes, does not overlap a)
 *
 * Computes out[i] = a[0] + ... + a[i] for 0 <= i < n.
 *
 * Implementation:
 *   * The running total c is kept broadcast in every 64-bit lane of a
 *     vector register (starts at 0).
 *   * Each block of elements is prefix-scanned within its own lanes,
 *     then the running total is added to all lanes, the block is stored,
 *     and the final lane (the new running total) is re-broadcast.
 *   * If CPU and OS support AVX2, blocks of 4 int64 are handled with ymm
 *     registers; otherwise an SSE2 loop handles 2 int64 per iteration.
 *     Leftover elements are finished with a scalar rolling-sum loop.
 *   * No stack frame, no calls, only caller-saved registers.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        /*
         * Dispatch: use the ymm path only when the CPU reports AVX2 and
         * the OS has the ymm state enabled (OSXSAVE / XCR0).
         */
        pushq   %rbx                    /* cpuid clobbers %rbx */
        movl    $1, %eax
        cpuid                           /* ecx bit27 = OSXSAVE, bit28 = AVX */
        andl    $0x18000000, %ecx
        cmpl    $0x18000000, %ecx
        jne     .Lno_avx2
        xorl    %ecx, %ecx
        xgetbv                          /* eax = XCR0[31:0] */
        andl    $0x6, %eax              /* XMM state (bit1) | YMM state (bit2) */
        cmpl    $0x6, %eax
        jne     .Lno_avx2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid                           /* leaf 7: ebx bit 5 = AVX2 */
        testl   $0x20, %ebx
        je      .Lno_avx2
        popq    %rbx
        jmp     .Lavx2

.Lno_avx2:
        popq    %rbx
        jmp     .Lsse2

        /* ---------------- AVX2 fast path: 4 int64 per iteration -------- */
.Lavx2:
        movq    %rdi, %rcx              /* number of complete 4-element blocks */
        shrq    $2, %rcx
        vpxor   %ymm3, %ymm3, %ymm3     /* running total, broadcast everywhere */
        vpxor   %ymm2, %ymm2, %ymm2     /* zero vector for the blends */
        testq   %rcx, %rcx
        jz      .Lavx_tail

        .p2align 4
.Lavx_loop:
        /* load one block: ymm0 = [a0, a1, a2, a3] (lane 0 = lowest) */
        vmovdqu (%rsi), %ymm0

        /* scan step 1: s[i] += s[i-1], with s[-1] = 0 */
        vpermq  $0x90, %ymm0, %ymm1     /* [a0, a0, a1, a2] */
        vpblendd $0x01, %ymm2, %ymm1, %ymm1 /* [0, a0, a1, a2] */
        vpaddq  %ymm1, %ymm0, %ymm0     /* [a0, a0+a1, a1+a2, a2+a3] */

        /* scan step 2: s[i] += s[i-2], with s[-1] = s[-2] = 0 */
        vpermq  $0x40, %ymm0, %ymm1     /* [s0, s0, s0, s1] */
        vpblendd $0x03, %ymm2, %ymm1, %ymm1 /* [0, 0, s0, s1] */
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
        vextracti128 $0, %ymm3, %xmm0
        vmovq   %xmm0, %r9              /* scalar copy of the running total */

        movq    %rdi, %rcx              /* leftover element count, 0..3 */
        andq    $3, %rcx
        jz      .Lavx_ret
.Lavx_tloop:
        movq    (%rsi), %rax
        addq    %rax, %r9
        movq    %r9, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lavx_tloop
.Lavx_ret:
        vzeroupper
        ret

        /* ---------------- SSE2 fallback: 2 int64 per iteration --------- */
.Lsse2:
        movq    %rdi, %rcx              /* number of complete 2-element blocks */
        shrq    $1, %rcx
        pxor    %xmm3, %xmm3            /* running total, broadcast everywhere */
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
        movdqa  %xmm0, %xmm3
        shufpd  $3, %xmm0, %xmm3        /* total = high lane, broadcast */
        addq    $16, %rsi
        addq    $16, %rdx
        decq    %rcx
        jnz     .Lsse_loop

.Lsse_tail:
        movq    %xmm3, %r9              /* scalar copy of the running total */

        movq    %rdi, %rcx              /* leftover element count, 0..1 */
        andq    $1, %rcx
        jz      .Lsse_ret
        movq    (%rsi), %rax
        addq    %rax, %r9
        movq    %r9, (%rdx)
.Lsse_ret:
        ret

        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
