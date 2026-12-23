/*
 * prefix_sum(long n, const long *a, long *out)
 *
 * out[i] = a[0] + a[1] + ... + a[i]
 *
 * The sum is computed block wise: each block is prefix summed in vector
 * registers and then offset by the running (broadcast) carry of the previous
 * blocks.  Four longs per iteration with AVX2 (falling back to two longs per
 * iteration with SSE2 on machines without AVX2), scalars for the tail.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        /* %rdi = n, %rsi = a, %rdx = out */

        pushq   %rbx                   /* CPUID clobbers %rbx             */
        movq    %rdx, %r9              /* %r9 = out                       */
        xorl    %r8d, %r8d             /* %r8 = running sum               */

        /* ------------------------------------------------------------ *
         * CPUID/XGETBV: is AVX2 usable (and are the YMM states saved)?
         * CPUID clobbers only %rax/%rbx/%rcx/%rdx.
         * ------------------------------------------------------------ */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        bt      $27, %ecx              /* OSXSAVE */
        jnc     .Lsse2
        bt      $28, %ecx              /* AVX     */
        jnc     .Lsse2
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax               /* XCR0.SSE | XCR0.AVX */
        cmpl    $6, %eax
        jne     .Lsse2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        bt      $5, %ebx               /* AVX2 */
        jnc     .Lsse2

        /* ------------------------------------------------------------ *
         * AVX2 path: 4 x long per iteration.
         *   %ymm4 = all zeroes   (blend mask source)
         *   %ymm5 = carry broadcast over all four lanes
         * ------------------------------------------------------------ */
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5

        .p2align 4
.Lavx2_loop:
        cmpq    $4, %rdi
        jb      .Lavx2_end

        vmovdqu (%rsi), %ymm0                  /* [x0 x1 x2 x3]              */
        vpermq  $0x90, %ymm0, %ymm1            /* [x0 x0 x1 x2]              */
        vpblendd $0x03, %ymm4, %ymm1, %ymm1    /* [ 0 x0 x1 x2]              */
        vpaddq  %ymm1, %ymm0, %ymm2            /* [x0 x0+x1 x1+x2 x2+x3]     */
        vpermq  $0x40, %ymm2, %ymm1            /* [t0 t0 t0 t1]              */
        vpblendd $0x0f, %ymm4, %ymm1, %ymm1    /* [ 0  0  t0 t1]             */
        vpaddq  %ymm1, %ymm2, %ymm0            /* inclusive prefix of block  */
        vpaddq  %ymm5, %ymm0, %ymm0            /* add offset of previous blocks */
        vmovdqu %ymm0, (%r9)
        vpermq  $0xff, %ymm0, %ymm5            /* new carry == out[i+3]      */

        addq    $32, %rsi
        addq    $32, %r9
        subq    $4, %rdi
        jmp     .Lavx2_loop

.Lavx2_end:
        movq    %xmm5, %r8                     /* scalar carry for the tail  */
        vzeroupper
        jmp     .Ltail

        /* ------------------------------------------------------------ *
         * SSE2 fallback: 2 x long per iteration.
         * ------------------------------------------------------------ */
.Lsse2:
        pxor    %xmm4, %xmm4                   /* zero vector                */
        pxor    %xmm5, %xmm5                   /* carry broadcast = 0        */

        .p2align 4
.Lsse2_loop:
        cmpq    $2, %rdi
        jb      .Lsse2_end

        movdqu  (%rsi), %xmm0                  /* [x0 x1]                    */
        movdqa  %xmm4, %xmm1                   /* [0  0]                     */
        punpcklqdq %xmm0, %xmm1                /* [0  x0]                    */
        paddq   %xmm1, %xmm0                   /* [x0  x0+x1]                */
        paddq   %xmm5, %xmm0                   /* add offset of previous blocks */
        movdqu  %xmm0, (%r9)
        pshufd  $0xee, %xmm0, %xmm5            /* new carry == out[i+1]      */

        addq    $16, %rsi
        addq    $16, %r9
        subq    $2, %rdi
        jmp     .Lsse2_loop

.Lsse2_end:
        movq    %xmm5, %r8                     /* scalar carry for the tail  */

        /* ------------------------------------------------------------ *
         * Scalar tail: zero or more remaining elements.
         * ------------------------------------------------------------ */
.Ltail:
        testq   %rdi, %rdi
        jz      .Ldone

.Ltail_loop:
        movq    (%rsi), %rax
        addq    %rax, %r8
        movq    %r8, (%r9)
        addq    $8, %rsi
        addq    $8, %r9
        subq    $1, %rdi
        jnz     .Ltail_loop

.Ldone:
        popq    %rbx
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
