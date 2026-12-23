/*
 *    void prefix_sum(long n, const long *a, long *out);
 *
 *    out[i] = a[0] + a[1] + ... + a[i]        for 0 <= i < n
 *
 * System V AMD64 ABI:      %rdi = n,  %rsi = a,  %rdx = out
 *
 * Internal registers:
 *    %r12 = n, %r13 = a, %r14 = out          (callee saved / restored)
 *    %r8 = source pointer, %r9 = destination pointer, %r10 = elements left
 *    %ymm2 = running total, broadcast over all lanes
 *
 * Strategy:
 *  * AVX2 fast path: 4 qwords per iteration.  Inside one vector the
 *    four partial sums are built with a small SIMD scan
 *    (shift+add, shift-across-lanes, add), the total of all previously
 *    seen elements is carried in %ymm2 (all lanes equal) and the new
 *    total is taken from the top lane of the result vector.
 *  * The 0..3 trailing elements (and everything when AVX2 is
 *    unavailable) are finished by a plain scalar loop that continues
 *    the same running total.
 *  * AVX2 is detected at run time (CPUID + XGETBV), so the code is
 *    safe on every x86-64 machine and never executes an instruction
 *    the CPU lacks.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        testq   %rdi, %rdi
        jle     .Lreturn

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        movq    %rdi, %r12                      /* n   */
        movq    %rsi, %r13                      /* a   */
        movq    %rdx, %r14                      /* out */

        /* ---------- AVX2 feature detection (CPUID + XGETBV) ---------- */
        xorl    %eax, %eax
        cpuid
        cmpl    $7, %eax                        /* leaf 7 available?    */
        jb      .Lscalar
        movl    $1, %eax
        cpuid
        testl   $0x08000000, %ecx               /* OSXSAVE   (bit 27)   */
        jz      .Lscalar
        testl   $0x10000000, %ecx               /* AVX       (bit 28)   */
        jz      .Lscalar
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                        /* XMM and YMM state    */
        cmpl    $6, %eax
        jne     .Lscalar
        xorl    %ecx, %ecx
        movl    $7, %eax
        cpuid
        testl   $0x20, %ebx                     /* AVX2      (bit 5)    */
        jz      .Lscalar

        /* =================== AVX2: 4 qwords / iteration ============== */
        movq    %r13, %r8                       /* src                  */
        movq    %r14, %r9                       /* dst                  */
        movq    %r12, %r10                      /* elements remaining   */
        vpxor   %ymm2, %ymm2, %ymm2             /* running total = 0    */

        cmpq    $4, %r10
        jb      .Lavx2_tail

        .p2align 4
.Lavx2_loop:
        vmovdqu (%r8), %ymm0                    /* v = [ a    b    c       d      ] */
        vpslldq $8, %ymm0, %ymm1                /* t = [ 0    a    0       c      ] */
        vpaddq  %ymm1, %ymm0, %ymm0             /* v = [ a    a+b  c       c+d    ] */
        vpermq  $0x55, %ymm0, %ymm1             /* t = [ a+b  a+b  a+b     a+b    ] */
        vperm2i128 $0x08, %ymm1, %ymm1, %ymm3   /* t = [ 0    0    a+b     a+b    ] */
        vpaddq  %ymm3, %ymm0, %ymm0             /* v = [ a    a+b  a+b+c   a+b+c+d ] */
        vpaddq  %ymm2, %ymm0, %ymm0             /* + total of earlier elements    */
        vmovdqu %ymm0, (%r9)                    /* out[i..i+3]                    */
        vpermq  $0xff, %ymm0, %ymm2             /* new running total (all lanes)  */
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .Lavx2_loop

.Lavx2_tail:
        movq    %xmm2, %rax                     /* running total in %rax */
        testq   %r10, %r10
        jz      .Lavx2_done

.Lavx2_tail_loop:
        addq    (%r8), %rax
        movq    %rax, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %r10
        jnz     .Lavx2_tail_loop

.Lavx2_done:
        vzeroupper
        jmp     .Lepilogue

        /* ==================== scalar fallback path =================== */
.Lscalar:
        movq    %r13, %r8                       /* src                  */
        movq    %r14, %r9                       /* dst                  */
        movq    %r12, %r10                      /* elements remaining   */
        xorl    %eax, %eax                      /* running total = 0    */

.Lscalar_loop:
        addq    (%r8), %rax
        movq    %rax, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %r10
        jnz     .Lscalar_loop

.Lepilogue:
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx

.Lreturn:
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
