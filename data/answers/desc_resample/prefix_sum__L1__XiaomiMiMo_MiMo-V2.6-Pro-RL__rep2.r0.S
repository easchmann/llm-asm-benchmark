/* -------------------------------------------------------------------------
 *  x86-64 Linux, System V AMD64 ABI
 *
 *  void prefix_sum(long n, const long *a, long *out);
 *      %rdi = n    (number of 64-bit elements, >= 1)
 *      %rsi = a    (input,  n elements)
 *      %rdx = out  (output, n elements, no overlap with a)
 *
 *  Computes out[i] = a[0] + a[1] + ... + a[i].
 *
 *  Method:
 *   - tiny scalar prologue aligns `out` to a 32-byte boundary (0-3 elements)
 *   - AVX2 4-element inclusive scans (5 vector ops per block), 4 blocks
 *     = 16 elements per main iteration; the running carry is kept broadcast
 *     in ymm7, and the per-block carries are chained with 1-cycle vpaddq.
 *   - a 4-element loop handles the remainder, and a scalar loop handles the
 *     last 0-3 elements.
 * ------------------------------------------------------------------------- */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        vpxor      %ymm7, %ymm7, %ymm7            /* ymm7 = running total, broadcast */
        vmovdqa    .Lmask(%rip), %ymm15           /* ymm15 = [0, 0, -1, -1] */

        testq      %rdi, %rdi
        jz         .Ldone

        /* ---- scalar prologue: align `out` to 32 bytes ------------------ */
        movq       %rdx, %rcx
        andq       $31, %rcx
        jz         .Laligned
        negq       %rcx
        addq       $32, %rcx                      /* 8, 16 or 24 bytes */
        shrq       $3, %rcx                       /* 1, 2 or 3 elements */
        cmpq       %rcx, %rdi                     /* never process more than n */
        jae        .Lpre_ready
        movq       %rdi, %rcx
.Lpre_ready:
        movq       %rcx, %r8
        xorl       %eax, %eax                     /* scalar running total = 0 */
.Lpre_loop:
        addq       (%rsi), %rax
        movq       %rax, (%rdx)
        addq       $8, %rsi
        addq       $8, %rdx
        decq       %rcx
        jnz        .Lpre_loop
        subq       %r8, %rdi
        vmovq      %rax, %xmm7
        vpbroadcastq %xmm7, %ymm7

.Laligned:
        cmpq       $16, %rdi
        jl         .Ltail_chk

        .p2align 4
/* ---- main loop: 16 elements (4 x 4) ---------------------------------- */
.Lloop16:
        vmovdqu    (%rsi),    %ymm1
        vmovdqu    32(%rsi),  %ymm2
        vmovdqu    64(%rsi),  %ymm3
        vmovdqu    96(%rsi),  %ymm4

        /* inclusive scan of a 4-element block:
         *   t   = x + (x << 8 bytes)          -> [q0, q0+q1, q2, q2+q3]
         *   s   = broadcast(t[1])             -> q0+q1
         *   t   = t + (s masked to lanes 2,3) -> [q0, q0+q1, q0+q1+q2, total] */
        vpslldq    $8, %ymm1, %ymm5
        vpaddq     %ymm1, %ymm5, %ymm5
        vpermq     $0x55, %ymm5, %ymm6
        vpand      %ymm15, %ymm6, %ymm6
        vpaddq     %ymm6, %ymm5, %ymm1

        vpslldq    $8, %ymm2, %ymm5
        vpaddq     %ymm2, %ymm5, %ymm5
        vpermq     $0x55, %ymm5, %ymm6
        vpand      %ymm15, %ymm6, %ymm6
        vpaddq     %ymm6, %ymm5, %ymm2

        vpslldq    $8, %ymm3, %ymm5
        vpaddq     %ymm3, %ymm5, %ymm5
        vpermq     $0x55, %ymm5, %ymm6
        vpand      %ymm15, %ymm6, %ymm6
        vpaddq     %ymm6, %ymm5, %ymm3

        vpslldq    $8, %ymm4, %ymm5
        vpaddq     %ymm4, %ymm5, %ymm5
        vpermq     $0x55, %ymm5, %ymm6
        vpand      %ymm15, %ymm6, %ymm6
        vpaddq     %ymm6, %ymm5, %ymm4

        /* block totals (last element of each scan) -> carry chain */
        vpermq     $0xff, %ymm1, %ymm0
        vpaddq     %ymm0, %ymm7,  %ymm8           /* carry for block 1 */
        vpermq     $0xff, %ymm2, %ymm0
        vpaddq     %ymm0, %ymm8,  %ymm9           /* carry for block 2 */
        vpermq     $0xff, %ymm3, %ymm0
        vpaddq     %ymm0, %ymm9,  %ymm10          /* carry for block 3 */
        vpermq     $0xff, %ymm4, %ymm0            /* total of block 3...4 */

        vpaddq     %ymm7,  %ymm1, %ymm1
        vpaddq     %ymm8,  %ymm2, %ymm2
        vpaddq     %ymm9,  %ymm3, %ymm3
        vpaddq     %ymm10, %ymm4, %ymm4
        vpaddq     %ymm0,  %ymm10, %ymm7          /* next running total */

        vmovdqu    %ymm1, (%rdx)
        vmovdqu    %ymm2, 32(%rdx)
        vmovdqu    %ymm3, 64(%rdx)
        vmovdqu    %ymm4, 96(%rdx)

        addq       $128, %rsi
        addq       $128, %rdx
        subq       $16, %rdi
        cmpq       $16, %rdi
        jge        .Lloop16

.Ltail_chk:
        cmpq       $4, %rdi
        jl         .Lscalar

        .p2align 4
/* ---- 4-element tail loop --------------------------------------------- */
.Lloop4:
        vmovdqu    (%rsi), %ymm1
        vpslldq    $8, %ymm1, %ymm5
        vpaddq     %ymm1, %ymm5, %ymm5
        vpermq     $0x55, %ymm5, %ymm6
        vpand      %ymm15, %ymm6, %ymm6
        vpaddq     %ymm6, %ymm5, %ymm1
        vpaddq     %ymm7, %ymm1, %ymm1            /* add running total */
        vpermq     $0xff, %ymm1, %ymm7            /* new running total = out[last] */
        vmovdqu    %ymm1, (%rdx)

        addq       $32, %rsi
        addq       $32, %rdx
        subq       $4, %rdi
        cmpq       $4, %rdi
        jge        .Lloop4

/* ---- scalar tail: 0-3 elements --------------------------------------- */
.Lscalar:
        testq      %rdi, %rdi
        jz         .Ldone
        vmovq      %xmm7, %rax                    /* current running total */
.Lscalar_loop:
        addq       (%rsi), %rax
        movq       %rax, (%rdx)
        addq       $8, %rsi
        addq       $8, %rdx
        decq       %rdi
        jnz        .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size      prefix_sum, .-prefix_sum

        .section   .rodata
        .align 32
.Lmask:
        .quad      0, 0, -1, -1

        .section   .note.GNU-stack,"",@progbits
